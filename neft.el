;;; neft.el --- Fast Denote-oriented text search UI -*- lexical-binding: t; -*-

;; Copyright (C) 2026 nekomimist
;; SPDX-License-Identifier: MIT

;; Author: nekomimist
;; Version: 0.1.0
;; Package-Requires: ((emacs "28.1"))
;; Keywords: convenience, outlines, files
;; URL: https://github.com/nekomimist/neft

;;; Commentary:

;; neft provides a Deft-inspired search buffer backed by an external Go
;; executable.  It is designed for Denote-oriented text note trees.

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

(defconst neft--package-version-fallback "0.1.0"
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
  "Return the git release tag for this package's version, such as \"v0.1.0\"."
  (concat "v" (neft--package-version)))

(defun neft--platform-slug ()
  "Return the platform slug for prebuilt neft downloads, such as \"linux-amd64\".
Signal a `user-error' naming `system-type' and `system-configuration'
and pointing at building from source with \"make build\" when either
the operating system or the CPU architecture has no published
prebuilt executable."
  (let* ((os (cond
              ((memq system-type '(gnu/linux gnu gnu/kfreebsd)) "linux")
              (t nil)))
         (raw-arch (car (split-string system-configuration "-")))
         (arch (cond
                ((member raw-arch '("x86_64" "amd64")) "amd64")
                ((member raw-arch '("aarch64" "arm64")) "arm64")
                (t nil))))
    (unless (and os arch)
      (user-error
       "No prebuilt neft executable for system-type `%s' / system-configuration `%s'; build from source with `make build'"
       system-type system-configuration))
    (format "%s-%s" os arch)))

(defun neft--asset-basename ()
  "Return the base name of the neft release asset for this platform.
The name has no extension, for example \"neft-v0.1.0-linux-amd64\"."
  (format "neft-%s-%s" (neft--release-tag) (neft--platform-slug)))

(defun neft--asset-url (&optional suffix)
  "Return the download URL for the current platform's release asset.
SUFFIX, when non-nil, is appended to the URL, for example \".sha256\"
to fetch the checksum file instead of the tarball itself."
  (format "%s%s/%s.tar.gz%s"
          neft-download-base-url
          (neft--release-tag)
          (neft--asset-basename)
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
  (eql (alist-get 'protocol probe) neft--protocol-version))

(defun neft--resolve-program ()
  "Return the neft executable to run, or nil when none is available."
  (or (and (file-name-absolute-p neft-program)
           (file-executable-p neft-program)
           neft-program)
      (executable-find neft-program)
      (let ((downloaded (expand-file-name "neft" neft-binary-directory)))
        (and (file-executable-p downloaded) downloaded))))

(defun neft--using-downloaded-binary-p ()
  "Return non-nil when the resolved neft executable is a downloaded copy.
\"Downloaded\" means the executable resolved by `neft--resolve-program'
lives inside `neft-binary-directory'."
  (let ((resolved (neft--resolve-program)))
    (and resolved (file-in-directory-p resolved neft-binary-directory))))

(defun neft--rebuild-hint ()
  "Return guidance shown when the neft executable appears to be stale."
  (if (neft--using-downloaded-binary-p)
      "Run `M-x neft-install-binary' to fetch a matching build."
    "Rebuild the executable (make build) and check `neft-program'."))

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
          (write-region (point) (point-max) dest nil 'silent))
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

(defun neft--extract-tarball (archive dest-dir)
  "Extract the neft executable from ARCHIVE into DEST-DIR.
Return the path to the extracted executable.  Signal a `user-error'
when the \"tar\" program is not found on the variable `exec-path' or
extraction fails."
  (unless (executable-find "tar")
    (user-error "The `tar' program is required to extract %s but was not found"
                archive))
  (make-directory dest-dir t)
  (with-temp-buffer
    (let ((status (call-process "tar" nil t nil "-xzf" archive "-C" dest-dir "neft")))
      (unless (eql status 0)
        (user-error "Failed to extract %s:\n%s" archive (buffer-string))))
    (let ((bin (expand-file-name "neft" dest-dir)))
      (set-file-modes bin #o755)
      bin)))

(defvar neft--binary-verified (make-hash-table :test 'equal)
  "Set of neft executable paths already confirmed protocol-compatible.
Used by `neft--ensure-binary' to avoid re-probing an executable that
was already found compatible earlier in the session.")

;;;###autoload
(defun neft-install-binary ()
  "Download and install a prebuilt neft executable for this platform.
The executable is downloaded from `neft-download-base-url', verified
against its published SHA-256 checksum, and extracted into
`neft-binary-directory'."
  (interactive)
  (neft--platform-slug)
  (let ((tmp (make-temp-file "neft-download" t))
        (asset (neft--asset-basename)))
    (unwind-protect
        (let ((archive (expand-file-name (concat asset ".tar.gz") tmp))
              (checksum-file (expand-file-name (concat asset ".tar.gz.sha256") tmp)))
          (message "neft: downloading %s..." asset)
          (neft--download-file (neft--asset-url) archive)
          (neft--download-file (neft--asset-url ".sha256") checksum-file)
          (neft--verify-checksum
           archive
           (neft--parse-sha256-file
            (with-temp-buffer
              (insert-file-contents checksum-file)
              (buffer-string))))
          (make-directory neft-binary-directory t)
          (neft--extract-tarball archive neft-binary-directory)
          (neft--clear-version-probe-cache)
          (clrhash neft--binary-verified)
          (message "neft: installed %s to %s" asset neft-binary-directory))
      (delete-directory tmp t))))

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

(defvar-local neft--query "")
(defvar-local neft--process nil)
(defvar-local neft--timer nil)
(defvar-local neft--generation 0)
(defvar-local neft--results nil)
(defvar-local neft--query-start nil)
(defvar-local neft--query-end nil)
(defvar-local neft--window-configuration nil)
(defvar-local neft--window-frame nil)
(defvar-local neft--echo-path nil)
(defvar-local neft--prompt-overlay nil
  "Zero-length overlay at `point-min' carrying the query label as its
`before-string'.  The label is display-only and never part of the buffer
text, so `point-min' always equals the start of the editable query and no
command can move point in front of it.")

(defvar neft-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "RET") #'neft-return-dwim)
    (define-key map (kbd "DEL") #'neft-delete-backward-char)
    (define-key map (kbd "C-h") #'neft-delete-backward-char)
    (define-key map (kbd "g") #'neft-refresh-or-insert)
    (define-key map (kbd "q") #'neft-quit-or-insert)
    (define-key map (kbd "C-c C-k") #'neft-clear-query)
    (define-key map (kbd "C-c C-s") #'neft-toggle-case-sensitivity)
    (define-key map [remap kill-line] #'neft-kill-line)
    (define-key map [remap forward-paragraph] #'neft-next-file)
    (define-key map [remap backward-paragraph] #'neft-previous-file)
    map)
  "Keymap for `neft-mode'.")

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
  (neft--ensure-binary)
  (neft--start-search))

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

(defun neft-refresh-or-insert ()
  "Insert g in the query row, otherwise refresh results."
  (interactive)
  (if (neft--in-query-p)
      (insert "g")
    (neft-refresh)))

(defun neft-quit-or-insert ()
  "Insert q in the query row, otherwise quit the neft window."
  (interactive)
  (if (neft--in-query-p)
      (insert "q")
    (neft-quit)))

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
  (let ((path (and neft-show-file-path-in-echo-area
                   (not (neft--in-query-p))
                   (get-text-property (point) 'neft-path))))
    (if (not path)
        (setq neft--echo-path nil)
      (unless (equal path neft--echo-path)
        (setq neft--echo-path path)
        (message "%s" path)))))

(defun neft--in-query-p (&optional position)
  (let ((position (or position (point))))
    (and (markerp neft--query-start)
         (<= (marker-position neft--query-start) position)
         (= (line-number-at-pos position) 1))))

(defun neft--next-file-heading-position (&optional position)
  (let ((origin (or position (point))))
    (cl-find-if (lambda (heading) (> heading origin))
                (neft--file-heading-positions))))

(defun neft--previous-file-heading-position (&optional position)
  (let ((origin (or position (point))))
    (cl-loop with previous = nil
             for heading in (neft--file-heading-positions)
             if (>= heading origin)
             return previous
             do (setq previous heading)
             finally return previous)))

(defun neft--file-heading-positions ()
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

(defun neft--schedule-search ()
  (when neft--timer
    (cancel-timer neft--timer))
  (setq neft--timer
        (run-at-time neft-debounce-seconds nil
                     (lambda (buffer)
                       (when (buffer-live-p buffer)
                         (with-current-buffer buffer
                           (neft--start-search))))
                     (current-buffer))))

(defun neft--start-search ()
  (unless neft-directories
    (user-error "Set `neft-directories' before using neft"))
  (cl-incf neft--generation)
  (neft--kill-process)
  (let* ((generation neft--generation)
         (args (neft--process-args neft--query))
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
           :command (cons (or (neft--resolve-program) neft-program) args)
           :noquery t
           :coding 'utf-8
           :filter #'neft--process-filter
           :sentinel #'neft--process-sentinel
           :stderr stderr))
    (process-put neft--process 'neft-buffer (current-buffer))
    (process-put neft--process 'neft-generation generation)
    (process-put neft--process 'neft-output nil)
    (process-put neft--process 'neft-stderr stderr)))

(defun neft--kill-process ()
  (when (process-live-p neft--process)
    (let ((stderr (process-get neft--process 'neft-stderr)))
      (delete-process neft--process)
      (when (process-live-p stderr)
        (delete-process stderr)))))

(defun neft--process-filter (process string)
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
                  (neft--handle-output output))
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
   (cl-mapcan (lambda (dir) (list (format "--root=%s" (expand-file-name dir))))
              neft-directories)))

(defun neft--handle-output (output)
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
              (setq neft--results result)
              (neft--render-results result))
          (neft--render-message
           (format "neft executable protocol %s does not match neft.el protocol %d.
%s"
                   (or protocol "missing") neft--protocol-version
                   (neft--rebuild-hint))))))))

(defun neft--parse-output (output)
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

(defun neft--render-empty ()
  (let ((inhibit-read-only t)
        (inhibit-modification-hooks t))
    (erase-buffer)
    (neft--ensure-prompt-overlay)
    (setq neft--query-start (point-min-marker))
    (insert neft--query)
    (setq neft--query-end (copy-marker (point)))
    (insert "\n\n")))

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
  (format "Search[%s]: " (if neft-case-sensitive "S" "i")))

(defun neft--render-results (result)
  (let ((query neft--query)
        (files (alist-get 'files result))
        (warnings (alist-get 'warnings result))
        (total-files (alist-get 'total_files result))
        (truncated (alist-get 'truncated result))
        (query-offset (and (neft--in-query-p)
                           (- (point) (marker-position neft--query-start)))))
    (let ((inhibit-read-only t)
          (old-path (get-text-property (point) 'neft-path))
          (old-line (get-text-property (point) 'neft-line)))
      (neft--render-empty)
      (neft--insert-warnings warnings)
      (neft--insert-truncation-notice truncated (length files) total-files)
      (if files
          (dolist (file files)
            (neft--insert-file file))
        (insert "No matches\n"))
      (setq neft--query query)
      (neft--protect-results)
      (cond
       (query-offset
        (goto-char (min (+ (marker-position neft--query-start) query-offset)
                        (marker-position neft--query-end))))
       ((and old-path old-line)
        (neft--goto-result old-path old-line))))))

(defun neft--goto-result (path line)
  (let ((position (point-min))
        (found nil))
    (while (and (not found) position)
      (if (and (equal (get-text-property position 'neft-path) path)
               (equal (get-text-property position 'neft-line) line))
          (setq found position)
        (setq position (next-single-property-change position 'neft-line))))
    (goto-char (or found (marker-position neft--query-end)))))

(defun neft--insert-file (file)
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
  (dolist (tag tags)
    (when (and (stringp tag) (not (string-empty-p tag)))
      (insert " " (propertize tag 'face 'neft-tag-face)))))

(defun neft--format-modified-date (modified)
  (when (and (stringp modified) (not (string-empty-p modified)))
    (condition-case nil
        (format-time-string "%Y-%m-%d" (date-to-time modified))
      (error nil))))

(defun neft--insert-snippet (path snippet)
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
  (add-text-properties (1+ (marker-position neft--query-end)) (point-max)
                       '(read-only t
                         front-sticky (read-only))))

(defun neft--render-message (text)
  (let ((inhibit-read-only t))
    (neft--render-empty)
    (insert text "\n")
    (neft--protect-results)))

(defun neft--stale-binary-error-p (text)
  "Return non-nil when TEXT looks like a Go `flag' package parse error.
This is the single most likely failure mode when neft.el passes a
flag that an older, stale neft executable does not recognize yet."
  (let ((case-fold-search nil))
    (string-match-p
     "^\\(?:flag provided but not defined:\\|flag needs an argument:\\|invalid value .+ for flag \\)"
     text)))

(defun neft--render-error (event output)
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
