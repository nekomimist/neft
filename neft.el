;;; neft.el --- Fast Denote-oriented text search UI -*- lexical-binding: t; -*-

;; Copyright (C) 2026 nekomimist
;; SPDX-License-Identifier: MIT

;; Author: nekomimist <nekomist@gmail.com>
;; Version: 0.3.0
;; Package-Requires: ((emacs "28.1"))
;; Keywords: convenience, outlines, files
;; URL: https://github.com/nekomimist/neft

;;; Commentary:

;; neft is a fast, Deft-inspired search buffer for browsing and grepping a
;; tree of plain-text notes, with an emphasis on Denote-style file naming
;; and metadata.  Searching itself is delegated to an external "neft" Go
;; executable, which walks `neft-directories' and streams back JSON
;; results; neft.el only renders that response and manages the query UI.
;;
;; The executable is obtained one of two ways: on Linux and Windows, `M-x
;; neft-install-binary' downloads a prebuilt binary for your platform, or
;; offers to do so automatically depending on `neft-auto-download-binary';
;; on any platform, "make build" in the project checkout builds it from
;; source and installs it as `neft-program'.
;;
;; Entry point: `M-x neft' opens the search buffer.  Type to search;
;; results update after a short debounce.  RET opens the file at point,
;; or reruns the search when point is in the query row.
;;
;; Key customization variables: `neft-directories' and
;; `neft-file-extensions' choose what is searched; `neft-recursive' and
;; `neft-case-sensitive' control how; `neft-max-files',
;; `neft-snippets-when-many', and `neft-snippets-when-few' control how
;; much of a large result set is shown.

;;; Code:

(require 'cl-lib)
(require 'json)
(require 'subr-x)
(require 'url)
(require 'lisp-mnt)

(defgroup neft nil
  "Fast text note search UI backed by the neft executable."
  :group 'convenience)

(defcustom neft-directories nil
  "Directories or text files searched by `neft'."
  :type '(repeat directory)
  :group 'neft)

(defcustom neft-file-extensions '("org")
  "File extensions searched by `neft'.

Extensions may be written with or without a leading dot."
  :type '(repeat string)
  :group 'neft)

(defcustom neft-recursive t
  "Whether `neft' searches child directories."
  :type 'boolean
  :group 'neft)

(defcustom neft-case-sensitive nil
  "Whether `neft' matches case sensitively."
  :type 'boolean
  :group 'neft)
(make-variable-buffer-local 'neft-case-sensitive)

(defcustom neft-use-org-title t
  "Whether `neft' prefers #+title metadata over filename-derived titles."
  :type 'boolean
  :group 'neft)

(defcustom neft-program "neft"
  "Path to the neft executable."
  :type 'file
  :group 'neft)

(defcustom neft-binary-directory (locate-user-emacs-file "neft/bin/")
  "Directory where a downloaded neft executable is installed."
  :type 'directory
  :group 'neft)

(defcustom neft-wsl-windows-program "neft.exe"
  "Windows executable for WSL searches confined to Windows drives.
Use a WSL path for an absolute override.  Set to nil to use the Linux
executable for every search.  An absolute `neft-program' also pins
searches to the configured native executable."
  :type '(choice (const :tag "Use Linux executable" nil) file)
  :group 'neft)

(defcustom neft-wsl-binary-directory nil
  "WSL directory for the downloaded Windows executable.
By default use the Windows user's LocalAppData/neft/bin directory."
  :type '(choice (const :tag "Windows LocalAppData" nil) directory)
  :group 'neft)

(defcustom neft-auto-download-binary 'ask
  "Whether `neft' downloads a matching neft executable automatically.

`ask' prompts before downloading.  `always' downloads without asking.
`never' never downloads and only warns when no compatible executable
is available."
  :type '(choice (const :tag "Ask before downloading" ask)
                 (const :tag "Always download automatically" always)
                 (const :tag "Never download" never))
  :group 'neft)

(defcustom neft-download-base-url
  "https://github.com/nekomimist/neft/releases/download/"
  "Base URL used to download prebuilt neft executables.

Override this to point at a mirror."
  :type 'string
  :group 'neft)

(defcustom neft-debounce-seconds 0.15
  "Seconds to wait after input before starting a search."
  :type 'number
  :group 'neft)

(defcustom neft-input-method-composition-variables
  '(quail-translating
    quail-converting
    skk-henkan-mode
    mozc-preedit-in-session-flag)
  "Variables that are non-nil while an input method is composing.
Each element is a symbol naming a variable an input method sets while
it still holds un-committed input in the buffer.  A variable that is
not bound is simply ignored, so listing one here never requires the
matching package to be installed.

`neft--schedule-search' consults these through
`neft--input-method-composing-p' and postpones the debounced search
while any of them is non-nil: half-composed text is noise to search
for, and the render that follows a search would otherwise run while
the input method still owns part of the query row.

The defaults cover Quail-based methods (`quail-translating' and
`quail-converting', which back every input method built on Quail,
including the Japanese ones), SKK (`skk-henkan-mode'), and mozc
\(`mozc-preedit-in-session-flag').  Use
`neft-input-method-composing-functions' for anything not expressible
as a single variable."
  :type '(repeat symbol)
  :group 'neft)

(defcustom neft-input-method-composing-functions nil
  "Extra predicates reporting that an input method is composing.
Each element is a function of no arguments returning non-nil while an
input method holds un-committed input.  This is the escape hatch for
input methods whose state is not readable from a single variable; see
`neft-input-method-composition-variables' for the common case and for
why neft waits at all."
  :type '(repeat function)
  :group 'neft)

(defcustom neft-many-results-threshold 50
  "File-count threshold where neft switches to compact snippets.

0 means always use the compact snippet mode.  This default mirrors
`search.DefaultManyThreshold' in the Go executable, which is the
source of truth; the two are not linked automatically."
  :type 'integer
  :group 'neft)

(defcustom neft-snippets-when-many 1
  "Snippet count per file when many files match.

0 means show no snippets, just the file heading and match count.  This
default mirrors `search.DefaultSnippetsWhenMany' in the Go executable,
which is the source of truth; the two are not linked automatically."
  :type 'integer
  :group 'neft)

(defcustom neft-snippets-when-few 5
  "Snippet count per file when fewer files match.

0 means show no snippets, just the file heading and match count.  This
default mirrors `search.DefaultSnippetsWhenFew' in the Go executable,
which is the source of truth; the two are not linked automatically."
  :type 'integer
  :group 'neft)

(defcustom neft-max-files 500
  "Cap on the number of files a search response carries.

0 means unlimited; this differs from `neft-snippets-when-many' and
`neft-snippets-when-few', where 0 means literally zero.  When the cap
truncates a response, a notice is shown above the results.  This default
mirrors `search.DefaultMaxFiles' in the Go executable, which is the source
of truth; the two are not linked automatically."
  :type 'integer
  :group 'neft)

(defcustom neft-restore-window-configuration t
  "Whether `neft' restores the previous window layout when quitting."
  :type 'boolean
  :group 'neft)

(defcustom neft-show-file-path-in-echo-area t
  "Whether point movement over results shows the file path in the echo area."
  :type 'boolean
  :group 'neft)

(defcustom neft-compact-result-spacing nil
  "Whether `neft' omits blank lines between file results."
  :type 'boolean
  :group 'neft)

(defface neft-query-face
  '((t :inherit minibuffer-prompt))
  "Face for the query label."
  :group 'neft)

(defface neft-file-face
  '((t :inherit font-lock-function-name-face :weight bold))
  "Face for file result headers."
  :group 'neft)

(defface neft-path-face
  '((t :inherit shadow))
  "Face for file paths."
  :group 'neft)

(defface neft-date-face
  '((t :inherit shadow))
  "Face for file modified dates."
  :group 'neft)

(defface neft-tag-face
  '((t :inherit secondary-selection :height 0.85))
  "Face for note tags in file result headers."
  :group 'neft)

(defface neft-match-face
  '((t :inherit isearch))
  "Face for highlighted matches."
  :group 'neft)

(defface neft-warning-face
  '((t :inherit warning))
  "Face for search warnings reported by the executable."
  :group 'neft)

(defconst neft--protocol-version 2
  "JSON protocol version this package expects from the neft executable.
Search responses carrying a different `protocol' value are rejected
with a prompt to rebuild the executable.")

(defconst neft--source-file (or load-file-name buffer-file-name)
  "Path to this file, used to read the package version header.")

(defconst neft--package-version-fallback "0.3.0"
  "Package version used when the `Version:' header cannot be read.")

(defvar neft--package-version-cache nil
  "Cached result of `neft--package-version'.")

(defun neft--package-version ()
  "Return this package's version string from its own file header.
The value is read once via `lm-header' against `neft--source-file' and
cached in `neft--package-version-cache'.  When the header cannot be
read, `neft--package-version-fallback' is used instead."
  (or neft--package-version-cache
      (setq neft--package-version-cache
            (or (ignore-errors
                  (lm-with-file neft--source-file
                    (lm-header "version")))
                neft--package-version-fallback))))

(defun neft--release-tag ()
  "Return the git release tag for this package's version, such as \"v0.3.0\"."
  (concat "v" (neft--package-version)))

(defvar neft--wsl-roots nil
  "Pairs of WSL root paths and their Windows equivalents for this request.")

(defun neft--command-line (program &rest args)
  "Run PROGRAM with ARGS and return its output without the final newline."
  (with-temp-buffer
    (when (eql 0 (apply #'call-process program nil (list t nil) nil args))
      (string-trim-right (buffer-string) "[\r\n]+"))))

(defconst neft--wsl-p
  (and (eq system-type 'gnu/linux)
       (or (getenv "WSL_DISTRO_NAME")
           (ignore-errors
             (with-temp-buffer
               (insert-file-contents "/proc/sys/kernel/osrelease")
               (string-match-p "microsoft" (downcase (buffer-string)))))))
  "Non-nil when Emacs runs under Windows Subsystem for Linux.")

(defun neft--wsl-root-map ()
  "Translate all search roots if this search can use the WSL Windows backend."
  (when (and neft--wsl-p
             (eq system-type 'gnu/linux)
             neft-wsl-windows-program
             (not (file-name-absolute-p neft-program))
             (executable-find "wslpath"))
    (catch 'native
      (mapcar (lambda (dir)
                (let* ((root (directory-file-name (expand-file-name dir)))
                       (win (unless (file-remote-p root)
                              (neft--command-line "wslpath" "-m" root))))
                  (unless (and win (string-match-p "\\`[A-Za-z]:/" win))
                    (throw 'native nil))
                  (cons root win)))
              neft-directories))))

(defun neft--local-result-path (path roots)
  "Map Windows PATH back to its WSL spelling using request ROOTS."
  (let ((name (subst-char-in-string ?\\ ?/ path)))
    (or (cl-loop for (local . win) in roots
                 for prefix = (file-name-as-directory win)
                 when (equal name win) return local
                 when (string-prefix-p prefix name)
                 return (concat (file-name-as-directory local)
                                (substring name (length prefix))))
        path)))

(defun neft--binary-system ()
  "Return the operating system of the selected search executable."
  (if neft--wsl-roots 'windows-nt system-type))

(cl-defun neft--binary-name (&optional (system (neft--binary-system)))
  "Return the executable filename for SYSTEM."
  (if (eq system 'windows-nt) "neft.exe" "neft"))

(defun neft--platform-slug (&optional system)
  "Return the platform slug for prebuilt neft downloads, such as \"linux-amd64\".
SYSTEM defaults to the operating system of the selected search executable.
Signal a `user-error' naming `system-type' and `system-configuration'
and pointing at building from source with \"make build\" when either
the operating system or the CPU architecture has no published
prebuilt executable."
  (let* ((system (or system (neft--binary-system)))
         (os (cond
              ((eq system 'windows-nt) "windows")
              ((memq system '(gnu/linux gnu gnu/kfreebsd)) "linux")
              (t nil)))
         (raw-arch (car (split-string system-configuration "-")))
         (arch (cond
                ((member raw-arch '("x86_64" "amd64")) "amd64")
                ((member raw-arch '("aarch64" "arm64")) "arm64")
                (t nil))))
    (unless (and os arch)
      (user-error
       "No prebuilt neft executable for system-type `%s' / system-configuration `%s'; build from source with `make build'"
       system system-configuration))
    (format "%s-%s" os arch)))

(defun neft--asset-basename (&optional system)
  "Return the base name of the neft release asset for SYSTEM or the search backend.
The name has no extension, for example \"neft-v0.3.0-linux-amd64\"."
  (format "neft-%s-%s" (neft--release-tag) (neft--platform-slug system)))

(defun neft--asset-url (&optional suffix asset)
  "Return the download URL for the current platform's release asset.
ASSET defaults to the base name for the selected search backend.
SUFFIX, when non-nil, is appended to the URL, for example \".sha256\"
to fetch the checksum file instead of the tarball itself."
  (format "%s%s/%s.tar.gz%s"
          neft-download-base-url
          (neft--release-tag)
          (or asset (neft--asset-basename))
          (or suffix "")))

(defvar neft--version-probe-cache (make-hash-table :test 'equal)
  "Memoization table mapping a program path to its version probe result.
Each value is a cons cell of the form (t . RESULT), so a failed probe
\(RESULT is nil) is distinguished from \"not probed yet\".")

(defun neft--version-probe-1 (program)
  "Run \"PROGRAM version --format=json\" and return its parsed output.
Return nil when PROGRAM cannot be executed, exits with a non-zero
status, or its output cannot be parsed as JSON."
  (condition-case nil
      (with-temp-buffer
        (let ((status (call-process program nil t nil "version" "--format=json")))
          (and (eql status 0)
               (neft--parse-output (buffer-string)))))
    (error nil)))

(defun neft--version-probe (program)
  "Return the parsed `version --format=json' output of PROGRAM.
The result, including a failed probe, is memoized per PROGRAM for the
current session in `neft--version-probe-cache' so a missing or
incompatible executable is not reprobed on every call.  See
`neft--clear-version-probe-cache' to reset the memo."
  (let ((cached (gethash program neft--version-probe-cache)))
    (if cached
        (cdr cached)
      (let ((result (neft--version-probe-1 program)))
        (puthash program (cons t result) neft--version-probe-cache)
        result))))

(defun neft--clear-version-probe-cache ()
  "Clear the memoized `neft--version-probe' results."
  (clrhash neft--version-probe-cache))

(defun neft--probe-compatible-p (probe)
  "Return non-nil when PROBE reports this package's expected protocol.
PROBE is a parsed `version --format=json' result, or nil."
  (and (eql (alist-get 'protocol probe) neft--protocol-version)
       (or (not (eq system-type 'windows-nt))
           (alist-get 'args_stdin probe))))

(defvar neft--wsl-install-directory-cache nil
  "Cached default WSL path for installing the Windows executable.")

(defun neft--wsl-install-directory ()
  "Return the Windows install directory as a WSL path, when available."
  (or neft-wsl-binary-directory
      neft--wsl-install-directory-cache
      (when-let* ((cmd (or (executable-find "cmd.exe")
                            (when-let* ((path (neft--command-line
                                               "wslpath" "-u" "C:/Windows/System32/cmd.exe")))
                              (and (file-executable-p path) path))))
                  (default-directory (file-name-directory cmd))
                  (win (let ((coding-system-for-read 'utf-16le))
                         (string-remove-prefix
                          "LOCALAPPDATA="
                          (or (neft--command-line cmd "/d" "/u" "/c" "set LOCALAPPDATA") ""))))
                  ((string-match-p "\\`[A-Za-z]:" win))
                  (local (neft--command-line "wslpath" "-u" win)))
        (setq neft--wsl-install-directory-cache (expand-file-name "neft/bin" local)))))

(cl-defun neft--binary-directory-path (&optional (system (neft--binary-system)))
  "Return the absolute install directory for SYSTEM, if known."
  (when-let* ((dir (if (and (eq system 'windows-nt) (eq system-type 'gnu/linux))
                       (neft--wsl-install-directory)
                     neft-binary-directory)))
    (file-name-as-directory (expand-file-name dir))))

(defun neft--downloaded-binary-path ()
  "Return the expected downloaded executable path, if known."
  (when-let* ((dir (neft--binary-directory-path)))
    (expand-file-name (neft--binary-name) dir)))

(defun neft--configured-program ()
  "Return the configured program for this search."
  (if neft--wsl-roots neft-wsl-windows-program neft-program))

(defun neft--resolve-program ()
  "Return the neft executable to run, or nil when none is available."
  (let ((program (neft--configured-program)))
    (or (and (file-name-absolute-p program)
             (file-executable-p program)
             program)
        (when-let* ((downloaded (neft--downloaded-binary-path)))
          (and (file-executable-p downloaded) downloaded))
        (executable-find program))))

(defun neft--using-downloaded-binary-p ()
  "Return non-nil when the resolved neft executable is a downloaded copy.
\"Downloaded\" means the executable resolved by `neft--resolve-program'
lives inside `neft-binary-directory'."
  (let ((resolved (neft--resolve-program)))
    (when-let* ((dir (neft--binary-directory-path)))
      (and resolved (file-in-directory-p resolved dir)))))

(defun neft--rebuild-hint ()
  "Return guidance shown when the neft executable appears to be stale."
  (if (neft--using-downloaded-binary-p)
      "Run `M-x neft-install-binary' to fetch a matching build."
    (cond
     (neft--wsl-roots
      "Rebuild with make build-windows and check `neft-wsl-windows-program'.")
     ((eq system-type 'windows-nt)
      "Rebuild neft.exe with make build-windows in WSL and check `neft-program'.")
     (t "Rebuild the executable (make build) and check `neft-program'."))))

(defun neft--download-file (url dest)
  "Download URL and write its response body to DEST.
Signal a `user-error' when URL cannot be reached at all or when its
HTTP response status is outside the 200-299 range.  This is the only
function in this package that touches the network, kept small and
side-effect-focused so tests can stub it out."
  (let ((buffer (url-retrieve-synchronously url t t 30)))
    (unless buffer
      (user-error "Could not reach %s" url))
    (unwind-protect
        (with-current-buffer buffer
          (goto-char (point-min))
          (unless (looking-at "HTTP/[0-9.]+ \\([0-9]+\\)")
            (user-error "Unexpected response from %s" url))
          (let ((status (string-to-number (match-string 1))))
            (unless (and (>= status 200) (< status 300))
              (user-error "Download of %s failed with HTTP status %d" url status)))
          (goto-char (point-min))
          (unless (re-search-forward "\r?\n\r?\n" nil t)
            (user-error "Could not find the end of HTTP headers for %s" url))
          (let ((coding-system-for-write 'no-conversion))
            (write-region (point) (point-max) dest nil 'silent)))
      (kill-buffer buffer))))

(defun neft--parse-sha256-file (text)
  "Return the first whitespace-delimited field of TEXT.
TEXT is the contents of a `sha256sum'-style checksum file, whose
first field is the hex-encoded digest."
  (car (split-string text nil t)))

(defun neft--verify-checksum (file expected)
  "Verify that FILE's SHA-256 digest matches EXPECTED.
The comparison is case-insensitive.  Signal a `user-error' naming both
digests when they differ."
  (let ((actual (with-temp-buffer
                  (insert-file-contents-literally file)
                  (secure-hash 'sha256 (current-buffer)))))
    (unless (string= (downcase actual) (downcase expected))
      (user-error "Checksum mismatch for %s: expected %s, got %s"
                  file expected actual))))

(cl-defun neft--extract-tarball (archive dest-dir &optional (binary (neft--binary-name)))
  "Extract BINARY from ARCHIVE into DEST-DIR.
Return the path to the extracted executable.  Signal a `user-error'
when the \"tar\" program is not found on the variable `exec-path' or
extraction fails."
  (unless (executable-find "tar")
    (user-error "The `tar' program is required to extract %s but was not found"
                archive))
  (let ((archive (expand-file-name archive))
        (dest-dir (file-name-as-directory (expand-file-name dest-dir))))
    (make-directory dest-dir t)
    (with-temp-buffer
      (let ((status (call-process "tar" nil t nil "-xzf" archive
                                  "-C" dest-dir binary)))
        (unless (eql status 0)
          (user-error "Failed to extract %s:\n%s" archive (buffer-string))))
      (let ((bin (expand-file-name binary dest-dir)))
        (set-file-modes bin #o755)
        bin))))

(defvar neft--binary-verified (make-hash-table :test 'equal)
  "Set of neft executable paths already confirmed protocol-compatible.
Used by `neft--ensure-binary' to avoid re-probing an executable that
was already found compatible earlier in the session.")

(defun neft--install-for-system (system)
  "Download, verify, and install the neft release for SYSTEM."
  (let* ((asset (neft--asset-basename system))
         (dest-dir (or (neft--binary-directory-path system)
                       (user-error "Set `neft-wsl-binary-directory' to a Windows drive directory")))
         (tmp (make-temp-file "neft-download" t)))
    (unwind-protect
        (let ((archive (expand-file-name (concat asset ".tar.gz") tmp))
              (checksum-file (expand-file-name (concat asset ".tar.gz.sha256") tmp)))
          (message "neft: downloading %s..." asset)
          (neft--download-file (neft--asset-url nil asset) archive)
          (neft--download-file (neft--asset-url ".sha256" asset) checksum-file)
          (neft--verify-checksum
           archive
           (neft--parse-sha256-file
            (with-temp-buffer
              (insert-file-contents checksum-file)
              (buffer-string))))
          (make-directory dest-dir t)
          (neft--extract-tarball archive dest-dir (neft--binary-name system))
          (neft--clear-version-probe-cache)
          (clrhash neft--binary-verified)
          (message "neft: installed %s in %s" asset dest-dir))
      (delete-directory tmp t))))

;;;###autoload
(defun neft-install-binary (&optional offer-companion)
  "Download and install the neft executable for the current search roots.
With OFFER-COMPANION, offer to install the other executable on WSL when
`neft-wsl-windows-program' is enabled.  Interactive calls set this flag."
  (interactive (list t))
  (let ((system (if (neft--wsl-root-map) 'windows-nt system-type)))
    (neft--install-for-system system)
    (when (and offer-companion neft--wsl-p neft-wsl-windows-program)
      (let ((other (if (eq system 'windows-nt) 'gnu/linux 'windows-nt)))
        (when (y-or-n-p (format "Also install the %s executable (%s)? "
                                (if (eq other 'windows-nt) "Windows" "Linux")
                                (neft--binary-name other)))
          (neft--install-for-system other))))))

(defun neft--warn-incompatible-binary (resolved probe)
  "Report why RESOLVED cannot be used as the neft executable.
PROBE is the parsed `version --format=json' output from RESOLVED, or
nil when the probe failed or RESOLVED itself is nil.  This only calls
`message'; it never signals."
  (message
   "neft: %s  Run `M-x neft-install-binary' to fetch a compatible build."
   (cond
    ((null resolved)
     "no neft executable found.")
    ((null probe)
     (format "found `%s' but it did not respond to `version --format=json'."
             resolved))
    ((and (eq system-type 'windows-nt)
          (eql (alist-get 'protocol probe) neft--protocol-version)
          (not (alist-get 'args_stdin probe)))
     (format "%s needs rebuilding for Windows UTF-8 search input." resolved))
    (t
     (format "found `%s' reporting protocol %s, but this package needs protocol %d."
             resolved (or (alist-get 'protocol probe) "missing")
             neft--protocol-version)))))

(defun neft--ensure-binary ()
  "Make sure a protocol-compatible neft executable is available.
Resolve the configured program and probe its protocol version.
Depending on `neft-auto-download-binary', download a matching build
automatically, ask before downloading, or merely warn via
`neft--warn-incompatible-binary'.  Compatible resolutions are memoized
in `neft--binary-verified' for the rest of the session."
  (let ((resolved (neft--resolve-program)))
    (if (and resolved (gethash resolved neft--binary-verified))
        t
      (let ((probe (and resolved (neft--version-probe resolved))))
        (if (neft--probe-compatible-p probe)
            (progn (puthash resolved t neft--binary-verified) t)
          (cond
           ((eq neft-auto-download-binary 'never)
            (neft--warn-incompatible-binary resolved probe)
            nil)
           ((or (eq neft-auto-download-binary 'always)
                (y-or-n-p "Download a compatible neft executable now? "))
            (neft-install-binary)
            (let* ((resolved (neft--resolve-program))
                   (probe (and resolved (neft--version-probe resolved))))
              (if (neft--probe-compatible-p probe)
                  (progn (puthash resolved t neft--binary-verified) t)
                (neft--warn-incompatible-binary resolved probe)
                nil)))
           (t
            (neft--warn-incompatible-binary resolved probe)
            nil)))))))

(defvar-local neft--query ""
  "The current search query text.
Kept in sync with the editable query row by `neft--after-change'.")

(defvar-local neft--process nil
  "The live search process for this buffer's current query, or nil.
Started by `neft--start-search' and terminated by `neft--kill-process'.")

(defvar-local neft--timer nil
  "The pending debounce timer that will call `neft--start-search', or nil.
Set by `neft--schedule-search' and cancelled there if a new edit
arrives before it fires.")

(defvar-local neft--generation 0
  "Counter incremented each time a new search is started.
`neft--process-sentinel' compares this against the value captured
when its process was launched, so results from a search superseded
by a later one are discarded instead of rendered.")

(defvar-local neft--results nil
  "The most recently parsed search response alist, or nil.
Set by `neft--handle-output' and re-rendered by
`neft-toggle-case-sensitivity' without starting a new search.")

(defvar-local neft--query-start nil
  "Marker at the start of the editable query text.
Always positioned at `point-min'; the prompt label before it lives
in `neft--prompt-overlay', not in the buffer text.  Set once, when
`neft--render-empty' first builds the query row, and then left alone:
re-rendering results never rebuilds the row, so this marker -- and any
marker, overlay, or text property an input method left on the row --
survives every render.  See `neft--query-row-live-p'.")

(defvar-local neft--query-end nil
  "Marker at the end of the editable query text.
Text at or after this marker is the read-only results area protected
by `neft--protect-results'.  Updated by `neft--after-change' as the
query is edited, and consulted by `neft--in-query-p' and
`neft-kill-line'.  It also marks where `neft--render-empty' starts
clearing on a re-render: everything from here to `point-max' is the
disposable results area, everything before it is the query row and is
never rebuilt.")

(defvar-local neft--window-configuration nil
  "Window configuration saved when `neft' first displayed this buffer, or nil.
Consumed and cleared by `neft--restore-window-configuration'.")

(defvar-local neft--window-frame nil
  "The frame `neft--window-configuration' was captured on, or nil.
Checked by `neft--restore-window-configuration' so a configuration is
not restored onto a frame that has since been deleted.")

(defvar-local neft--echo-path nil
  "The file path last shown in the echo area, or nil.
Set by `neft--echo-path-at-point' to avoid calling `message' again
for the same path on every command.")

(defvar-local neft--prompt-overlay nil
  "Zero-length overlay at `point-min' carrying the query label.
The label is held in the overlay's `before-string' and is
display-only, never part of the buffer text, so `point-min' always
equals the start of the editable query and no command can move point
in front of it.")

(defun neft--yield-in-query (command)
  "Return COMMAND unless point is in the query row.
Used as the `menu-item' `:filter' for the plain-letter bindings in
`neft-mode-map'.  Returning nil leaves the key genuinely unbound in
this keymap, so lookup falls through to whatever keymap the active
input method installed and then to `self-insert-command' in the global
map.  Binding a command that inserted the character itself would
bypass both, along with `post-self-insert-hook'."
  (unless (neft--in-query-p) command))

(defun neft--yield-to-input-method (command)
  "Return COMMAND unless an input method is composing in the query row.
Used as the `menu-item' `:filter' for RET in `neft-mode-map'.  When
point is in the query row and `neft--input-method-composing-p' is
non-nil, this returns nil, RET is unbound here, and lookup falls
through to the global `newline'.

That fall-through is the whole point: an input method may implement
its confirm key as advice on `newline' rather than as a keymap entry.
ddskk is the concrete case -- it binds only ASCII 32 to 126 in
`skk-j-mode-map' and implements 確定, including `skk-egg-like-newline',
by advising `newline' -- so RET has to actually reach `newline' for a
henkan to be confirmed.

With `skk-egg-like-newline' non-nil the confirmation inserts no
newline at all; without it the newline that follows is folded into a
space by `neft--after-change', which keeps the query a single line.
Either way the edit schedules a search, which `neft--schedule-search'
releases on the first tick after composition ends.  When nothing is
composing, RET stays `neft-return-dwim'."
  (unless (and (neft--in-query-p)
               (neft--input-method-composing-p))
    command))

(defvar neft-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "RET")
      '(menu-item "" neft-return-dwim :filter neft--yield-to-input-method))
    (define-key map (kbd "DEL") #'neft-delete-backward-char)
    (define-key map (kbd "C-h") #'neft-delete-backward-char)
    (define-key map (kbd "g")
      '(menu-item "" neft-refresh :filter neft--yield-in-query))
    (define-key map (kbd "q")
      '(menu-item "" neft-quit :filter neft--yield-in-query))
    (define-key map (kbd "C-c C-k") #'neft-clear-query)
    (define-key map (kbd "C-c C-s") #'neft-toggle-case-sensitivity)
    (define-key map [remap kill-line] #'neft-kill-line)
    (define-key map [remap forward-paragraph] #'neft-next-file)
    (define-key map [remap backward-paragraph] #'neft-previous-file)
    map)
  "Keymap for `neft-mode'.
Three keys are bound through a `menu-item' `:filter' rather than
directly, so that they can step aside for the active input method:
`g' and `q' via `neft--yield-in-query', and RET via
`neft--yield-to-input-method'.  Each filter documents when and why it
returns nil.

The remaining bindings need no such treatment.  Where an input method
does bind one of these keys, its own minor-mode or translation keymap
already outranks the major mode map; where it does not -- ddskk, for
one, leaves backspace alone by default -- the neft command is the
right one to run anyway.  The help key aliased to
`neft-delete-backward-char' is the one that must stay bound here:
letting it fall through would reach `help-command', not the input
method.")

;;;###autoload
(define-derived-mode neft-mode fundamental-mode "neft"
  "Major mode for the neft search buffer."
  (setq-local buffer-read-only nil)
  (setq-local truncate-lines t)
  (setq-local completion-at-point-functions nil)
  (neft--disable-completion-preview)
  (add-hook 'after-change-functions #'neft--after-change nil t)
  (add-hook 'post-command-hook #'neft--echo-path-at-point nil t)
  (add-hook 'kill-buffer-hook #'neft--restore-window-configuration nil t))

(defun neft--disable-completion-preview ()
  "Disable `completion-preview-mode' in the current buffer when active.
`neft-mode' derives from `fundamental-mode', which does not turn this
off automatically, and the preview UI makes no sense over the query
row."
  (when (and (fboundp 'completion-preview-mode)
             (bound-and-true-p completion-preview-mode))
    (completion-preview-mode -1)))

;;;###autoload
(defun neft ()
  "Open the neft search buffer."
  (interactive)
  (let ((buffer (get-buffer-create "*neft*"))
        (window-configuration (current-window-configuration))
        (frame (selected-frame)))
    (pop-to-buffer buffer)
    (when neft-restore-window-configuration
      (delete-other-windows))
    (unless (derived-mode-p 'neft-mode)
      (neft-mode)
      (neft--render-empty))
    (when (and neft-restore-window-configuration
               (not neft--window-configuration))
      (setq neft--window-configuration window-configuration
            neft--window-frame frame))
    (goto-char neft--query-end)
    (neft-refresh)))

(defun neft-refresh ()
  "Run a neft search for the current query."
  (interactive)
  (let ((neft--wsl-roots (neft--wsl-root-map)))
    (neft--ensure-binary)
    (neft--start-search)))

(defun neft-return-dwim ()
  "Refresh from the query row or open the result at point."
  (interactive)
  (if (neft--in-query-p)
      (neft-refresh)
    (neft-open-result)))

(defun neft-delete-backward-char ()
  "Delete backward in the query row."
  (interactive)
  (cond
   ((not (neft--in-query-p))
    (user-error "Move to the search row to edit the query"))
   ((> (point) (marker-position neft--query-start))
    (call-interactively #'delete-backward-char))))

(defun neft-quit ()
  "Quit neft and restore the window layout saved at startup."
  (interactive)
  (unless (neft--restore-window-configuration)
    (quit-window)))

(defun neft-clear-query ()
  "Clear the neft query."
  (interactive)
  (let ((inhibit-read-only t))
    (delete-region (marker-position neft--query-start)
                   (marker-position neft--query-end))
    (setq neft--query ""
          neft--query-end (copy-marker neft--query-start t))
    (neft--schedule-search)))

(defun neft-toggle-case-sensitivity ()
  "Toggle case-sensitive searching in the current neft buffer."
  (interactive)
  (setq neft-case-sensitive (not neft-case-sensitive))
  (if neft--results
      (neft--render-results neft--results)
    (neft--render-empty))
  (neft-refresh)
  (message "neft case %s"
           (if neft-case-sensitive "sensitive" "insensitive")))

(defun neft-open-result ()
  "Open the result at point."
  (interactive)
  (let ((path (get-text-property (point) 'neft-path))
        (line (get-text-property (point) 'neft-line)))
    (unless path
      (user-error "No neft result at point"))
    (find-file path)
    (when line
      (goto-char (point-min))
      (forward-line (1- line)))))

(defun neft-kill-line ()
  "Kill query text to its end without deleting the query row newline."
  (interactive)
  (if (neft--in-query-p)
      (let ((query-end (marker-position neft--query-end)))
        (when (< (point) query-end)
          (kill-region (point) query-end)))
    (call-interactively #'kill-line)))

(defun neft-next-file ()
  "Move point to the next file result."
  (interactive)
  (when-let* ((position (neft--next-file-heading-position)))
    (goto-char position)))

(defun neft-previous-file ()
  "Move point to the previous file result."
  (interactive)
  (when-let* ((position (neft--previous-file-heading-position)))
    (goto-char position)))

(defun neft--echo-path-at-point ()
  "Show the file path at point in the echo area, once per path.
Called from `post-command-hook'.  Does nothing when point is in the
query row, `neft-show-file-path-in-echo-area' is nil, or point is
already on the path last shown, tracked in `neft--echo-path'."
  (let ((path (and neft-show-file-path-in-echo-area
                   (not (neft--in-query-p))
                   (get-text-property (point) 'neft-path))))
    (if (not path)
        (setq neft--echo-path nil)
      (unless (equal path neft--echo-path)
        (setq neft--echo-path path)
        (message "%s" path)))))

(defun neft--in-query-p (&optional position)
  "Return non-nil when POSITION is within the editable query row.
POSITION defaults to point.  The query row is line 1, at or after
`neft--query-start'."
  (let ((position (or position (point))))
    (and (markerp neft--query-start)
         (<= (marker-position neft--query-start) position)
         (= (line-number-at-pos position) 1))))

(defun neft--next-file-heading-position (&optional position)
  "Return the buffer position of the next file heading after POSITION.
POSITION defaults to point.  Return nil when no file heading follows
it.  See `neft--file-heading-positions'."
  (let ((origin (or position (point))))
    (cl-find-if (lambda (heading) (> heading origin))
                (neft--file-heading-positions))))

(defun neft--previous-file-heading-position (&optional position)
  "Return the buffer position of the file heading before POSITION.
POSITION defaults to point.  Return nil when no file heading precedes
it.  See `neft--file-heading-positions'."
  (let ((origin (or position (point))))
    (cl-loop with previous = nil
             for heading in (neft--file-heading-positions)
             if (>= heading origin)
             return previous
             do (setq previous heading)
             finally return previous)))

(defun neft--file-heading-positions ()
  "Return the buffer positions where the `neft-file-heading' property begins.
The positions are in ascending order and mark the start of each
rendered file result, as set by `neft--insert-file'."
  (let ((positions nil)
        (position (point-min))
        in-heading)
    (while (< position (point-max))
      (let ((heading (get-text-property position 'neft-file-heading)))
        (when (and heading (not in-heading))
          (push position positions))
        (setq in-heading heading)
        (setq position
              (or (next-single-property-change position 'neft-file-heading
                                               nil (point-max))
                  (point-max)))))
    (nreverse positions)))

(defun neft--restore-window-configuration ()
  "Restore the window layout saved in `neft--window-configuration', if any.
Do nothing when `neft-restore-window-configuration' is nil, no
configuration was saved, or the frame in `neft--window-frame' has
since been deleted.  Clears both variables regardless, so this
restores at most once.  Return non-nil when a configuration was
actually restored.  Installed on `kill-buffer-hook' by `neft-mode'
and also called directly by `neft-quit'."
  (when (and neft-restore-window-configuration
             neft--window-configuration)
    (let ((configuration neft--window-configuration)
          (frame neft--window-frame))
      (setq neft--window-configuration nil
            neft--window-frame nil)
      (when (or (not frame) (frame-live-p frame))
        (set-window-configuration configuration)
        t))))

(defun neft--after-change (beg end _len)
  "Keep the query row a single line and resync `neft--query' after an edit.
BEG and END delimit the changed region and _LEN is unused, as
required by `after-change-functions'.  Does nothing when the change
falls outside the query row.  Otherwise replaces any newline typed or
pasted into BEG..END with a space, updates `neft--query-end' and
`neft--query' from the buffer, and calls `neft--schedule-search'."
  (when (and (markerp neft--query-start)
             (>= beg (marker-position neft--query-start))
             (= (line-number-at-pos beg) 1))
    (when (and (> end beg)
               (save-excursion
                 (goto-char beg)
                 (search-forward "\n" end t)))
      (let ((inhibit-modification-hooks t)
            (inhibit-read-only t))
        (subst-char-in-region beg end ?\n ?\s)))
    (save-excursion
      (goto-char (marker-position neft--query-start))
      (set-marker neft--query-end (line-end-position)))
    (setq neft--query
          (buffer-substring-no-properties
           (marker-position neft--query-start)
           (marker-position neft--query-end)))
    (neft--schedule-search)))

(defun neft--input-method-composing-p ()
  "Return non-nil when an input method is holding un-committed input.
Non-nil means some input method still owns part of the query row: SKK
mid-henkan, a Quail method mid-translation, mozc mid-preedit.  The
answer is assembled from `neft-input-method-composition-variables',
whose entries are read only when actually bound, and from
`neft-input-method-composing-functions'.  Nothing here requires any
input-method package to be loaded."
  (or (cl-some (lambda (symbol)
                 (and (boundp symbol) (symbol-value symbol)))
               neft-input-method-composition-variables)
      (cl-some #'funcall neft-input-method-composing-functions)
      nil))

(defun neft--schedule-search ()
  "Schedule `neft--start-search' to run after `neft-debounce-seconds'.
Cancels any previously scheduled run in `neft--timer' first, so rapid
edits collapse into a single search once typing pauses.

When the timer fires while `neft--input-method-composing-p' reports an
input method mid-composition, the search is rescheduled rather than
run: the query row then holds half-composed text that is pointless to
search for, and the render that follows a search is better kept away
from a buffer the input method is still editing.  The search is
deferred, never dropped, so it happens on the first tick after the
composition is committed.  `neft-refresh' bypasses this entirely by
calling `neft--start-search' itself; an explicit refresh is always
honored."
  (when neft--timer
    (cancel-timer neft--timer))
  (setq neft--timer
        (run-at-time neft-debounce-seconds nil
                     (lambda (buffer)
                       (when (buffer-live-p buffer)
                         (with-current-buffer buffer
                           (setq neft--timer nil)
                           (if (neft--input-method-composing-p)
                               (neft--schedule-search)
                             (neft--start-search)))))
                     (current-buffer))))

(defun neft--start-search ()
  "Launch a neft search process for the current `neft--query'.
Signal a `user-error' when `neft-directories' is unset.  Otherwise
kill any previous search via `neft--kill-process', increment
`neft--generation', and start a new process in `neft--process' with a
paired stderr pipe process, recording the buffer, generation, and
stderr process as process properties for `neft--process-sentinel' to
read back."
  (unless neft-directories
    (user-error "Set `neft-directories' before using neft"))
  (cl-incf neft--generation)
  (neft--kill-process)
  (let* ((generation neft--generation)
         (neft--wsl-roots (or neft--wsl-roots (neft--wsl-root-map)))
         (args (neft--process-args neft--query))
         (program (or (neft--resolve-program)
                      (user-error "Could not find %s" (neft--configured-program))))
         (stderr (make-pipe-process
                  :name "neft-stderr"
                  :buffer nil
                  :noquery t
                  :coding 'utf-8
                  :filter #'neft--process-filter
                  :sentinel #'ignore)))
    (process-put stderr 'neft-output nil)
    (setq neft--process
          (make-process
           :name "neft"
           :buffer nil
           :connection-type 'pipe
           :command (cons program
                          (if (eq system-type 'windows-nt)
                              '("search" "--args-stdin")
                            args))
           :noquery t
           :coding 'utf-8
           :filter #'neft--process-filter
           :sentinel #'neft--process-sentinel
           :stderr stderr))
    (process-put neft--process 'neft-wsl-roots neft--wsl-roots)
    (process-put neft--process 'neft-buffer (current-buffer))
    (process-put neft--process 'neft-generation generation)
    (process-put neft--process 'neft-output nil)
    (process-put neft--process 'neft-stderr stderr)
    ;; Windows Emacs 30 uses CreateProcessA, which can corrupt Unicode argv.
    (when (eq system-type 'windows-nt)
      (process-send-string neft--process (json-encode (vconcat (cdr args))))
      (process-send-eof neft--process))))

(defun neft--kill-process ()
  "Terminate the search process in `neft--process' and its stderr pipe.
Does nothing when `neft--process' is not live."
  (when (process-live-p neft--process)
    (let ((stderr (process-get neft--process 'neft-stderr)))
      (delete-process neft--process)
      (when (process-live-p stderr)
        (delete-process stderr)))))

(defun neft--process-filter (process string)
  "Accumulate STRING from PROCESS into its `neft-output' property.
Chunks are consed on in reverse order; `neft--process-output'
reassembles them.  Used as the process filter for both the search
process and its stderr pipe process."
  (process-put process 'neft-output
               (cons string (process-get process 'neft-output))))

(defun neft--process-output (process)
  "Join the output chunks accumulated for PROCESS."
  (apply #'concat (nreverse (process-get process 'neft-output))))

(defconst neft--stderr-drain-timeout 0.5
  "Seconds to wait for the stderr pipe to finish before giving up.
A grandchild process that inherited the stderr file descriptor can
keep the pipe open long after the search process itself has exited;
without a deadline, draining it inside the process sentinel could
block indefinitely.")

(defun neft--process-sentinel (process event)
  "Handle PROCESS termination and dispatch its output for rendering.
EVENT is the process sentinel's status-change description string.
Does nothing until PROCESS has exited or been signalled, its buffer
is still live, and its recorded generation still matches
`neft--generation' in that buffer, so results from a search
superseded by a later one are discarded.  On a zero exit status,
discards the stderr pipe and hands stdout to `neft--handle-output';
otherwise drains stderr and renders both streams via
`neft--render-error'."
  (when (memq (process-status process) '(exit signal))
    (let ((buffer (process-get process 'neft-buffer))
          (output (neft--process-output process))
          (generation (process-get process 'neft-generation))
          (status (process-exit-status process)))
      (when (buffer-live-p buffer)
        (with-current-buffer buffer
          (when (= generation neft--generation)
            (if (= status 0)
                (progn
                  (neft--delete-stderr-process process)
                  (let ((neft--wsl-roots (process-get process 'neft-wsl-roots)))
                    (neft--handle-output output)))
              (neft--render-error
               event
               (string-join
                (delete "" (list (neft--stderr-output process) output))
                "\n")))))))))

(defun neft--delete-stderr-process (process)
  "Delete PROCESS's stderr pipe without draining it.
Used on the successful search path, where nothing needs the stderr
output and blocking to drain it first would be pointless."
  (let ((stderr (process-get process 'neft-stderr)))
    (when (process-live-p stderr)
      (delete-process stderr))))

(defun neft--stderr-output (process)
  "Drain and return the stderr output collected for PROCESS.
Waits up to `neft--stderr-drain-timeout' seconds for the stderr pipe
process recorded in PROCESS's `neft-stderr' property to finish on its
own, force-deletes it if it has not, and returns its accumulated
output via `neft--process-output'.  Return the empty string when
PROCESS has no recorded stderr process."
  (let ((stderr (process-get process 'neft-stderr)))
    (if (not stderr)
        ""
      (let ((deadline (+ (float-time) neft--stderr-drain-timeout)))
        (while (and (< (float-time) deadline)
                    (process-live-p stderr))
          (accept-process-output stderr 0.05)))
      (when (process-live-p stderr)
        (delete-process stderr))
      (neft--process-output stderr))))

(defun neft--process-args (query)
  "Return the command-line arguments for a neft search subprocess for QUERY.
Encodes the current values of `neft-recursive', `neft-case-sensitive',
`neft-use-org-title', `neft-many-results-threshold',
`neft-snippets-when-many', `neft-snippets-when-few', `neft-max-files',
`neft-file-extensions', and `neft-directories' as flags."
  (append
   (list "search"
         (format "--query=%s" query)
         "--format=json"
         (format "--recursive=%s" (if neft-recursive "true" "false"))
         (format "--case-sensitive=%s" (if neft-case-sensitive "true" "false"))
         (format "--use-org-title=%s" (if neft-use-org-title "true" "false"))
         (format "--many-threshold=%s" neft-many-results-threshold)
         (format "--snippets-when-many=%s" neft-snippets-when-many)
         (format "--snippets-when-few=%s" neft-snippets-when-few)
         (format "--max-files=%s" neft-max-files))
   (cl-mapcan (lambda (extension)
                (when-let* ((extension (string-trim extension))
                            ((not (string-empty-p extension))))
                  (list (format "--extension=%s" extension))))
              neft-file-extensions)
   (mapcar (lambda (root) (concat "--root=" root))
           (if neft--wsl-roots (mapcar #'cdr neft--wsl-roots)
             (mapcar #'expand-file-name neft-directories)))))

(defun neft--handle-output (output)
  "Parse OUTPUT as a search response and render it.
OUTPUT is the neft executable's stdout for a successful run, as JSON
text.  Renders a parse-failure message via `neft--render-message'
when OUTPUT cannot be parsed by `neft--parse-output'.  Otherwise
checks the response's `protocol' field against
`neft--protocol-version'; on a match, stores the parsed result in
`neft--results' and renders it with `neft--render-results', and on a
mismatch renders a protocol-mismatch message instead."
  (let ((result (condition-case err
                    (neft--parse-output output)
                  (error
                   (neft--render-message
                    (format "neft returned unreadable output: %s\n%s"
                            (error-message-string err)
                            (string-trim output)))
                   nil))))
    (when result
      (let ((protocol (alist-get 'protocol result)))
        (if (eql protocol neft--protocol-version)
            (progn
              (when neft--wsl-roots
                (dolist (file (alist-get 'files result))
                  (setf (alist-get 'path file)
                        (neft--local-result-path (alist-get 'path file)
                                                 neft--wsl-roots))))
              (setq neft--results result)
              (neft--render-results result))
          (neft--render-message
           (format "neft executable protocol %s does not match neft.el protocol %d.
%s"
                   (or protocol "missing") neft--protocol-version
                   (neft--rebuild-hint))))))))

(defun neft--parse-output (output)
  "Parse OUTPUT, a JSON string, into an alist.
Prefers the native `json-parse-string' when available, falling back
to `json-read-from-string' on older Emacs versions; both are
configured to decode JSON objects as alists, arrays as lists, and
\"false\"/\"null\" as nil."
  (if (fboundp 'json-parse-string)
      (json-parse-string output
                         :object-type 'alist
                         :array-type 'list
                         :null-object nil
                         :false-object nil)
    (let ((json-object-type 'alist)
          (json-array-type 'list)
          (json-key-type 'symbol)
          (json-false nil))
      (json-read-from-string output))))

(defun neft--query-row-live-p ()
  "Return non-nil when this buffer already has a usable query row.
That means both `neft--query-start' and `neft--query-end' are markers
into the current buffer, the start marker sits on line 1, and the two
delimit a range that is still inside the buffer.  `neft--render-empty'
uses this to decide whether it must build the query row from scratch
or must leave the existing one strictly alone."
  (and (markerp neft--query-start)
       (markerp neft--query-end)
       (eq (marker-buffer neft--query-start) (current-buffer))
       (eq (marker-buffer neft--query-end) (current-buffer))
       (= (line-number-at-pos (marker-position neft--query-start)) 1)
       (<= (marker-position neft--query-start)
           (marker-position neft--query-end))
       (<= (marker-position neft--query-end) (point-max))))

(defun neft--render-empty ()
  "Clear the results area, building the query row first if there is none.
Used both to initialize a new neft buffer and as the first step of
`neft--render-results' and `neft--render-message'.

When `neft--query-row-live-p' is nil there is nothing worth keeping, so
the buffer is erased and the row is built: `neft--query-start' at
`point-min', the current `neft--query' text, `neft--query-end' after
it, and a blank line for results below.

When the row is already live it is left completely untouched -- text,
markers, overlays, text properties and all -- and only the region from
`neft--query-end' to `point-max' is replaced by the blank separator
line.  This is what makes input methods usable in the query row.  SKK
henkan markers, a `quail-overlay' mid-translation, and every other
kind of un-committed input live on line 1, and a render firing every
`neft-debounce-seconds' that erased and reinserted that line would
destroy them silently: the erase runs with `inhibit-modification-hooks'
bound, so the input method would never even hear that its text is
gone.  For the same reason the clearing runs inside `save-excursion',
because point may be sitting inside a composition.  Callers must
therefore place point themselves instead of assuming this leaves it at
`point-max'.

`neft--query-end' is restored explicitly afterwards because
`neft-clear-query' gives it insertion type t, which would otherwise
drag it along with the separator inserted at its position.  The prompt
overlay is refreshed through `neft--ensure-prompt-overlay' on both
paths, so a case-sensitivity toggle is picked up by a plain re-render."
  (let ((inhibit-read-only t)
        (inhibit-modification-hooks t))
    (if (neft--query-row-live-p)
        (save-excursion
          (let ((end (marker-position neft--query-end)))
            (delete-region end (point-max))
            (goto-char (point-max))
            (insert "\n\n")
            (set-marker neft--query-end end)))
      (erase-buffer)
      (setq neft--query-start (point-min-marker))
      (insert neft--query)
      (setq neft--query-end (copy-marker (point)))
      (insert "\n\n"))
    (neft--ensure-prompt-overlay)))

(defun neft--ensure-prompt-overlay ()
  "Create or reposition the query prompt overlay at `point-min'.
No `cursor' property is placed on the before-string: with a zero-length
overlay immediately followed by real buffer text, redisplay skips
display-only overlay glyphs and settles on the real buffer glyph at the
same charpos, so the cursor lands after the label."
  (unless (and neft--prompt-overlay (overlay-buffer neft--prompt-overlay))
    (setq neft--prompt-overlay
          (make-overlay (point-min) (point-min) (current-buffer) nil nil)))
  (move-overlay neft--prompt-overlay (point-min) (point-min))
  (overlay-put neft--prompt-overlay 'before-string
               (propertize (neft--query-label) 'face 'neft-query-face)))

(defun neft--query-label ()
  "Return the query prompt label text, reflecting `neft-case-sensitive'.
Used as the `before-string' installed by `neft--ensure-prompt-overlay'."
  (format "Search[%s]: " (if neft-case-sensitive "S" "i")))

(defun neft--render-results (result)
  "Redraw the results area to show RESULT, a parsed search response alist.
Clears the results area via `neft--render-empty' -- which leaves the
query row itself untouched whenever there already is one -- then
inserts any warnings, a truncation notice, and each file's results, or
\"No matches\" when RESULT has none.  Every insertion is done inside
`save-excursion' at `point-max', so drawing results never moves point
on its own.

Point is then placed by exactly one of three rules, chosen from where
it was before the render:

- in the query row: left strictly alone.  The row was not rebuilt, so
  there is no offset to restore, and moving point would break an input
  method's in-progress composition.
- on a result: moved back onto the same file and line via
  `neft--goto-result'.
- anywhere else: moved to `neft--query-end'.  `neft--goto-result' is
  deliberately not used here, because comparing against a nil
  `neft-path' would match unpropertized text and land on position 1."
  (let ((query neft--query)
        (files (alist-get 'files result))
        (warnings (alist-get 'warnings result))
        (total-files (alist-get 'total_files result))
        (truncated (alist-get 'truncated result))
        (in-query (neft--in-query-p)))
    (let ((inhibit-read-only t)
          (old-path (get-text-property (point) 'neft-path))
          (old-line (get-text-property (point) 'neft-line)))
      (neft--render-empty)
      (save-excursion
        (goto-char (point-max))
        (neft--insert-warnings warnings)
        (neft--insert-truncation-notice truncated (length files) total-files)
        (if files
            (dolist (file files)
              (neft--insert-file file))
          (insert "No matches\n")))
      (setq neft--query query)
      (neft--protect-results)
      (cond
       (in-query nil)
       ((and old-path old-line)
        (neft--goto-result old-path old-line))
       (t
        (goto-char (marker-position neft--query-end)))))))

(defun neft--goto-result (path line)
  "Move point to the result matching PATH and LINE.
Searches for text carrying `neft-path' equal to PATH and `neft-line'
equal to LINE.  Falls back to `neft--query-end' when no such result
is found in the current buffer, for example because the file no
longer matches."
  (let ((position (point-min))
        (found nil))
    (while (and (not found) position)
      (if (and (equal (get-text-property position 'neft-path) path)
               (equal (get-text-property position 'neft-line) line))
          (setq found position)
        (setq position (next-single-property-change position 'neft-line))))
    (goto-char (or found (marker-position neft--query-end)))))

(defun neft--insert-file (file)
  "Insert one search result for FILE at point.
FILE is an alist with `path', `title', `tags', `modified',
`match_count', and `snippets' keys from the parsed search response.
Inserts a heading line tagged with the `neft-file-heading',
`neft-path', and `neft-line' text properties for navigation, followed
by each snippet via `neft--insert-snippet'.  A trailing blank line is
added unless `neft-compact-result-spacing' is non-nil."
  (let ((path (alist-get 'path file))
        (title (alist-get 'title file))
        (tags (alist-get 'tags file))
        (modified (alist-get 'modified file))
        (match-count (alist-get 'match_count file))
        (snippets (alist-get 'snippets file)))
    (let ((start (point)))
      (when-let* ((date (neft--format-modified-date modified)))
        (insert (propertize date 'face 'neft-date-face) " "))
      (insert (propertize title 'face 'neft-file-face))
      (neft--insert-tags tags)
      (when (and match-count (> match-count 0))
        (insert (format " (%s)" match-count)))
      (add-text-properties start (point) `(neft-path ,path
                                                     neft-line 1
                                                     neft-file-heading t
                                                     help-echo ,path))
      (insert "\n"))
    (if snippets
        (dolist (snippet snippets)
          (neft--insert-snippet path snippet))
      nil)
    (unless neft-compact-result-spacing
      (insert "\n"))))

(defun neft--insert-warnings (warnings)
  "Insert each non-empty string in WARNINGS as a labeled warning line.
WARNINGS is the parsed response's `warnings' list.  Adds a trailing
blank line only when at least one warning was actually inserted."
  (let ((inserted nil))
    (dolist (warning warnings)
      (when (and (stringp warning) (not (string-empty-p warning)))
        (insert (propertize (concat "Warning: " warning)
                            'face 'neft-warning-face)
                "\n")
        (setq inserted t)))
    (when inserted
      (insert "\n"))))

(defun neft--insert-truncation-notice (truncated shown-count total-files)
  "Insert a notice when the response was capped by `neft-max-files'.
TRUNCATED is the JSON `truncated' value, SHOWN-COUNT is the number of
files actually rendered, and TOTAL-FILES is the JSON `total_files' value."
  (when truncated
    (insert (propertize
             (format "Showing %d of %d files. Narrow the query or raise `neft-max-files'."
                     shown-count total-files)
             'face 'neft-warning-face)
            "\n\n")))

(defun neft--insert-tags (tags)
  "Insert each non-empty string in TAGS, space-prefixed in `neft-tag-face'.
Called by `neft--insert-file' while building a file's heading line."
  (dolist (tag tags)
    (when (and (stringp tag) (not (string-empty-p tag)))
      (insert " " (propertize tag 'face 'neft-tag-face)))))

(defun neft--format-modified-date (modified)
  "Return MODIFIED, a timestamp string, formatted as \"YYYY-MM-DD\".
Return nil when MODIFIED is empty, not a string, or cannot be parsed
by `date-to-time'."
  (when (and (stringp modified) (not (string-empty-p modified)))
    (condition-case nil
        (format-time-string "%Y-%m-%d" (date-to-time modified))
      (error nil))))

(defun neft--insert-snippet (path snippet)
  "Insert one snippet line for PATH at point, highlighting its matches.
SNIPPET is an alist with `line', `text', and `matches' keys, where
each element of `matches' is an alist with `start' and `end'
character offsets into `text'.  Applies `neft-match-face' to each
match range and tags the whole line with `neft-path' and `neft-line'
text properties for `neft-open-result' and `neft--goto-result'."
  (let* ((line (alist-get 'line snippet))
         (text (or (alist-get 'text snippet) ""))
         (matches (alist-get 'matches snippet))
         (start (point)))
    (insert (format "%5s: " line))
    (let ((text-start (point)))
      (insert text)
      (insert "\n")
      (dolist (range matches)
        (let* ((match-start (alist-get 'start range))
               (match-end (alist-get 'end range))
               (beg (+ text-start match-start))
               (end (+ text-start match-end)))
          (when (and (<= text-start beg) (<= end (point)))
            (add-face-text-property beg end 'neft-match-face)))))
    (add-text-properties start (point) `(neft-path ,path neft-line ,line))))

(defun neft--protect-results ()
  "Make the results region, after the query row, read-only.
Applies `read-only' with `front-sticky' from just past
`neft--query-end' to the end of the buffer, so typing in the query
row cannot spill into rendered results."
  (add-text-properties (1+ (marker-position neft--query-end)) (point-max)
                       '(read-only t
                         front-sticky (read-only))))

(defun neft--render-message (text)
  "Replace the results area with a single plain-text TEXT message.
Clears the results area via `neft--render-empty' -- which preserves an
existing query row rather than rebuilding it -- inserts TEXT at
`point-max' inside `save-excursion', and reapplies
`neft--protect-results'.  Like `neft--render-results' it leaves point
where the user put it, so a message arriving mid-composition cannot
pull point out of the query row.  Used for parse errors, protocol
mismatches, and search failures instead of a normal results render."
  (let ((inhibit-read-only t))
    (neft--render-empty)
    (save-excursion
      (goto-char (point-max))
      (insert text "\n"))
    (neft--protect-results)))

(defun neft--stale-binary-error-p (text)
  "Return non-nil when TEXT matches a Go `flag' package parse error.
This is the single most likely failure mode when neft.el passes a
flag that an older, stale neft executable does not recognize yet."
  (let ((case-fold-search nil))
    (string-match-p
     "^\\(?:flag provided but not defined:\\|flag needs an argument:\\|invalid value .+ for flag \\)"
     text)))

(defun neft--render-error (event output)
  "Render a search failure combining EVENT and OUTPUT.
EVENT is the process sentinel's status-change string and OUTPUT is
the combined stderr and stdout text.  Renders via
`neft--render-message', appending `neft--rebuild-hint' when OUTPUT
matches a stale-binary flag-parsing error per
`neft--stale-binary-error-p'."
  (let ((details (string-trim (or output ""))))
    (neft--render-message
     (format "Search failed: %s\n%s%s"
             (string-trim event)
             details
             (if (neft--stale-binary-error-p details)
                 (concat "\n" (neft--rebuild-hint))
               "")))))

(provide 'neft)

;;; neft.el ends here
