;;; neft-test.el --- Tests for neft -*- lexical-binding: t; -*-

(require 'ert)
(require 'neft)

(ert-deftest neft-process-args-include-roots-and-thresholds ()
  (let ((neft-directories '("/tmp/a" "/tmp/b"))
        (neft-recursive t)
        (neft-case-sensitive nil)
        (neft-use-org-title t)
        (neft-file-extensions '("org"))
        (neft-many-results-threshold 12)
        (neft-snippets-when-many 1)
        (neft-snippets-when-few 4))
    (should (equal (neft--process-args "foo bar")
                   '("search" "--query=foo bar" "--format=json"
                     "--recursive=true"
                     "--case-sensitive=false"
                     "--use-org-title=true"
                     "--many-threshold=12"
                     "--snippets-when-many=1"
                     "--snippets-when-few=4"
                     "--max-files=500"
                     "--extension=org"
                     "--root=/tmp/a"
                     "--root=/tmp/b")))))

(ert-deftest neft-process-args-preserve-empty-query ()
  (let ((neft-directories '("/tmp/a"))
        (neft-file-extensions '("org")))
    (should (equal (neft--process-args "")
                   '("search" "--query=" "--format=json"
                     "--recursive=true"
                     "--case-sensitive=false"
                     "--use-org-title=true"
                     "--many-threshold=50"
                     "--snippets-when-many=1"
                     "--snippets-when-few=5"
                     "--max-files=500"
                     "--extension=org"
                     "--root=/tmp/a")))))

(ert-deftest neft-process-args-include-file-extensions ()
  (let ((neft-directories '("/tmp/a"))
        (neft-file-extensions '("org" ".txt" "")))
    (should (equal (neft--process-args "memo")
                   '("search" "--query=memo" "--format=json"
                     "--recursive=true"
                     "--case-sensitive=false"
                     "--use-org-title=true"
                     "--many-threshold=50"
                     "--snippets-when-many=1"
                     "--snippets-when-few=5"
                     "--max-files=500"
                     "--extension=org"
                     "--extension=.txt"
                     "--root=/tmp/a")))))

(ert-deftest neft-process-args-include-case-sensitive-mode ()
  (let ((neft-directories '("/tmp/a"))
        (neft-file-extensions '("org"))
        (neft-case-sensitive t))
    (should (equal (neft--process-args "memo")
                   '("search" "--query=memo" "--format=json"
                     "--recursive=true"
                     "--case-sensitive=true"
                     "--use-org-title=true"
                     "--many-threshold=50"
                     "--snippets-when-many=1"
                     "--snippets-when-few=5"
                     "--max-files=500"
                     "--extension=org"
                     "--root=/tmp/a")))))

(ert-deftest neft-process-args-include-org-title-mode ()
  (let ((neft-directories '("/tmp/a"))
        (neft-file-extensions '("org"))
        (neft-use-org-title nil))
    (should (equal (neft--process-args "memo")
                   '("search" "--query=memo" "--format=json"
                     "--recursive=true"
                     "--case-sensitive=false"
                     "--use-org-title=false"
                     "--many-threshold=50"
                     "--snippets-when-many=1"
                     "--snippets-when-few=5"
                     "--max-files=500"
                     "--extension=org"
                     "--root=/tmp/a")))))

(ert-deftest neft-render-results-highlights-match-ranges ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "kensaku")
    (neft--render-results
     '((query . "kensaku")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 1)
                  (snippets . (((line . 3)
                                (text . "検索 test")
                                (matches . (((start . 0) (end . 2))))))))))))
    (goto-char (point-min))
    (should (search-forward "alpha" nil t))
    (should (search-forward "検索" nil t))
    (let ((face (get-text-property (match-beginning 0) 'face)))
      (should (or (eq face 'neft-match-face)
                  (memq 'neft-match-face face))))))

(ert-deftest neft-render-results-highlights-indented-match-ranges ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "needle")
    (neft--render-results
     '((query . "needle")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 1)
                  (snippets . (((line . 3)
                                (text . "  needle")
                                (matches . (((start . 2) (end . 8))))))))))))
    (goto-char (point-min))
    (should (search-forward "  needle" nil t))
    (let ((face (get-text-property (+ (match-beginning 0) 2) 'face)))
      (should (or (eq face 'neft-match-face)
                  (memq 'neft-match-face face))))))

(ert-deftest neft-render-results-keeps-files-spaced-not-snippets ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "needle")
    (neft--render-results
     '((query . "needle")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 2)
                  (snippets . (((line . 1)
                                (text . "first needle")
                                (matches . (((start . 6) (end . 12)))))
                               ((line . 2)
                                (text . "second needle")
                                (matches . (((start . 7) (end . 13))))))))
                 ((path . "/tmp/b.org")
                  (title . "beta")
                  (match_count . 1)
                  (snippets . (((line . 3)
                                (text . "third needle")
                                (matches . (((start . 6) (end . 12))))))))))))
    (should (string-match-p
             "first needle\n    2: second needle\n\nbeta"
             (buffer-string)))
    (should-not (string-match-p
                 "first needle\n\n    2: second needle"
                 (buffer-string)))))

(ert-deftest neft-render-results-keeps-empty-query-files-single-spaced ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-results
     '((query . "")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 0)
                  (snippets . nil))
                 ((path . "/tmp/b.org")
                  (title . "beta")
                  (match_count . 0)
                  (snippets . nil))))))
    (should (string-match-p
             "alpha\n\nbeta"
             (buffer-string)))
    (should-not (string-match-p
                 "alpha\n\n\nbeta"
                 (buffer-string)))))

(ert-deftest neft-render-results-can-omit-blank-lines-between-files ()
  (let ((neft-compact-result-spacing t))
    (with-temp-buffer
      (neft-mode)
      (setq neft--query "")
      (neft--render-results
       '((query . "")
         (files . (((path . "/tmp/a.org")
                    (title . "alpha")
                    (match_count . 0)
                    (snippets . nil))
                   ((path . "/tmp/b.org")
                    (title . "beta")
                    (match_count . 0)
                    (snippets . nil))))))
      (should (string-match-p
               "alpha\nbeta"
               (buffer-string)))
      (should-not (string-match-p
                   "alpha\n\nbeta"
                   (buffer-string))))))

(ert-deftest neft-render-results-compact-spacing-keeps-snippets-adjacent ()
  (let ((neft-compact-result-spacing t))
    (with-temp-buffer
      (neft-mode)
      (setq neft--query "needle")
      (neft--render-results
       '((query . "needle")
         (files . (((path . "/tmp/a.org")
                    (title . "alpha")
                    (match_count . 2)
                    (snippets . (((line . 1)
                                  (text . "first needle")
                                  (matches . (((start . 6) (end . 12)))))
                                 ((line . 2)
                                  (text . "second needle")
                                  (matches . (((start . 7) (end . 13))))))))
                   ((path . "/tmp/b.org")
                    (title . "beta")
                    (match_count . 1)
                    (snippets . nil))))))
      (should (string-match-p
               "first needle\n    2: second needle\nbeta"
               (buffer-string)))
      (should-not (string-match-p
                   "second needle\n\nbeta"
                   (buffer-string)))
      (should-not (string-match-p
                   "first needle\n\n    2: second needle"
                   (buffer-string))))))

(ert-deftest neft-render-results-hides-file-path-in-help-echo ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-results
     '((query . "")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 0)
                  (snippets . nil))))))
    (goto-char (point-min))
    (should (search-forward "alpha" nil t))
    (let ((title-start (match-beginning 0)))
      (should (equal (get-text-property title-start 'help-echo)
                     "/tmp/a.org"))
      (should (equal (get-text-property title-start 'neft-path)
                     "/tmp/a.org")))
    (should-not (search-forward "/tmp/a.org" nil t))))

(ert-deftest neft-render-results-prefixes-title-with-modified-date ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-results
     '((query . "")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (modified . "2026-01-02T03:04:05Z")
                  (match_count . 0)
                  (snippets . nil))))))
    (goto-char (point-min))
    (should (search-forward "2026-01-02 alpha" nil t))
    (let ((heading-start (match-beginning 0)))
      (should (equal (get-text-property heading-start 'neft-path)
                     "/tmp/a.org"))
      (should (get-text-property heading-start 'neft-file-heading)))))

(ert-deftest neft-render-results-shows-tags-after-title ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-results
     '((query . "")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (tags . ("work" "memo"))
                  (modified . "2026-01-02T03:04:05Z")
                  (match_count . 0)
                  (snippets . nil))))))
    (goto-char (point-min))
    (should (search-forward "2026-01-02 alpha work memo" nil t))
    (goto-char (point-min))
    (should (search-forward "work" nil t))
    (let ((tag-start (match-beginning 0)))
      (should (equal (get-text-property tag-start 'face)
                     'neft-tag-face))
      (should (equal (get-text-property tag-start 'neft-path)
                     "/tmp/a.org"))
      (should (get-text-property tag-start 'neft-file-heading))
      (should (equal (get-text-property tag-start 'help-echo)
                     "/tmp/a.org")))))

(ert-deftest neft-render-results-omits-tag-spacing-without-tags ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-results
     '((query . "")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (tags . nil)
                  (match_count . 0)
                  (snippets . nil))))))
    (should (string-match-p "\\`\n\nalpha\n" (buffer-string)))
    (should-not (string-match-p "alpha " (buffer-string)))))

(ert-deftest neft-echoes-file-path-at-result-point ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-results
     '((query . "")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 0)
                  (snippets . nil))))))
    (let (messages)
      (cl-letf (((symbol-function 'message)
                 (lambda (format-string &rest args)
                   (push (apply #'format format-string args) messages))))
        (goto-char (point-min))
        (search-forward "alpha")
        (goto-char (match-beginning 0))
        (neft--echo-path-at-point)
        (should (equal messages '("/tmp/a.org")))
        (neft--echo-path-at-point)
        (should (equal messages '("/tmp/a.org")))
        (goto-char (marker-position neft--query-start))
        (neft--echo-path-at-point)
        (should (null neft--echo-path))))))

(ert-deftest neft-echo-path-at-point-respects-user-option ()
  (let ((neft-show-file-path-in-echo-area nil))
    (with-temp-buffer
      (neft-mode)
      (setq neft--query "")
      (neft--render-results
       '((query . "")
         (files . (((path . "/tmp/a.org")
                    (title . "alpha")
                    (match_count . 0)
                    (snippets . nil))))))
      (let (messages)
        (cl-letf (((symbol-function 'message)
                   (lambda (format-string &rest args)
                     (push (apply #'format format-string args) messages))))
          (goto-char (point-min))
          (search-forward "alpha")
          (goto-char (match-beginning 0))
          (neft--echo-path-at-point)
          (should (null messages))
          (should (null neft--echo-path)))))))

(ert-deftest neft-handle-output-keeps-results-in-neft-buffer ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--handle-output
     "{\"protocol\":2,\"files\":[{\"path\":\"/tmp/a.org\",\"title\":\"alpha\",\"modified\":\"2026-01-01T00:00:00Z\",\"match_count\":0,\"snippets\":null}]}")
    (should neft--results)
    (goto-char (point-min))
    (should (search-forward "alpha" nil t))
    (should-not (search-forward "No matches" nil t))))

(ert-deftest neft-prompt-label-is-display-only ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "abc")
    (neft--render-empty)
    (should-not (string-match-p "Search\\[" (buffer-string)))
    (should (equal (buffer-string) "abc\n\n"))
    (should (string-prefix-p "Search[i]: "
                             (overlay-get neft--prompt-overlay 'before-string)))))

(ert-deftest neft-query-start-is-always-point-min ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-empty)
    (should (= (point-min) (marker-position neft--query-start)))
    (setq neft--query "abc")
    (neft--render-results '((query . "abc") (files . nil)))
    (should (= (point-min) (marker-position neft--query-start)))
    (when neft--timer
      (cancel-timer neft--timer)
      (setq neft--timer nil))))

(ert-deftest neft-process-filter-keeps-output-out-of-neft-buffer ()
  (let ((process (start-process "neft-test-sleep" nil "sleep" "5")))
    (unwind-protect
        (with-temp-buffer
          (neft-mode)
          (setq neft--query "")
          (neft--render-empty)
          (process-put process 'neft-output nil)
          (neft--process-filter process "{\"query\":\"")
          (neft--process-filter process "\"}")
          (should (equal (neft--process-output process)
                         "{\"query\":\"\"}"))
          (should (equal (buffer-string) "\n\n")))
      (when (process-live-p process)
        (delete-process process)))))

(ert-deftest neft-handle-output-renders-parse-error-read-only ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--handle-output "this is not json")
    (should (string-match-p "unreadable output" (buffer-string)))
    (should (string-match-p "this is not json" (buffer-string)))
    (should-not neft--results)
    (goto-char (point-max))
    (should-error (insert "x") :type 'text-read-only)))

(ert-deftest neft-render-results-shows-warnings-before-files ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-results
     '((query . "")
       (warnings . ("skipping root: stat /gone: no such file or directory"))
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 0)
                  (snippets . nil))))))
    (goto-char (point-min))
    (should (search-forward "Warning: skipping root" nil t))
    (should (eq (get-text-property (match-beginning 0) 'face)
                'neft-warning-face))
    (should (search-forward "alpha" nil t))))

(ert-deftest neft-render-results-shows-truncation-notice-after-warnings ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-results
     '((warnings . ("skipping root: stat /gone: no such file or directory"))
       (total_files . 5)
       (truncated . t)
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 0)
                  (snippets . nil))))))
    (goto-char (point-min))
    (should (search-forward "Warning: skipping root" nil t))
    (should (search-forward "Showing 1 of 5 files" nil t))
    (should (eq (get-text-property (match-beginning 0) 'face)
                'neft-warning-face))
    (should (search-forward "alpha" nil t))
    (should (< (save-excursion (goto-char (point-min))
                                (search-forward "Showing 1 of 5 files"))
               (save-excursion (goto-char (point-min))
                                (search-forward "alpha"))))))

(ert-deftest neft-render-results-omits-truncation-notice-when-not-truncated ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-results
     '((total_files . 1)
       (truncated . nil)
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 0)
                  (snippets . nil))))))
    (should-not (string-match-p "Showing" (buffer-string)))))

(ert-deftest neft-parse-output-fallback-decodes-json-false-as-nil ()
  (let ((original-fboundp (symbol-function 'fboundp)))
    (cl-letf (((symbol-function 'fboundp)
               (lambda (symbol)
                 (if (eq symbol 'json-parse-string)
                     nil
                   (funcall original-fboundp symbol)))))
      (let ((result
             (neft--parse-output
              "{\"protocol\":2,\"files\":[],\"total_files\":0,\"truncated\":false}")))
        (should (assq 'truncated result))
        (should-not (alist-get 'truncated result))))))

(defmacro neft-test--with-pinned-binary-directory (&rest body)
  "Evaluate BODY with `neft-binary-directory' pinned to a fresh empty directory.
Any assertion about `neft--rebuild-hint' depends on
`neft--using-downloaded-binary-p', which asks whether the resolved
executable lives under `neft-binary-directory'.  Left at its default
that reads whatever the developer running the tests happens to have
installed in `~/.emacs.d/neft/bin/\=', so the same test passes on a clean
machine and fails on a working one.  Pinning the customization
variable -- not the path `neft--binary-directory-path\=' derives from it
-- makes the answer deterministic.  The directory is removed afterwards."
  (declare (indent 0) (debug t))
  `(let ((neft-binary-directory (make-temp-file "neft-binary-dir" t)))
     (unwind-protect
         (progn ,@body)
       (delete-directory neft-binary-directory t))))

(ert-deftest neft-handle-output-rejects-protocol-mismatch ()
  (neft-test--with-pinned-binary-directory
    (with-temp-buffer
      (neft-mode)
      (setq neft--query "")
      (neft--handle-output "{\"protocol\":999,\"query\":\"\",\"files\":[]}")
      (should (string-match-p "protocol 999" (buffer-string)))
      (should (string-match-p "make build" (buffer-string)))
      (should-not neft--results))))

(ert-deftest neft-handle-output-rejects-missing-protocol ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--handle-output "{\"query\":\"\",\"files\":[]}")
    (should (string-match-p "protocol missing" (buffer-string)))
    (should-not neft--results)))

(defun neft-test--run-search-with-program (script-body &optional downloaded)
  "Run a neft search against a shell script with SCRIPT-BODY, return buffer text.
With DOWNLOADED non-nil the script is installed as the `neft'
executable inside the pinned `neft-binary-directory', which is how
`neft--using-downloaded-binary-p' recognizes a downloaded build; the
default puts it in an unrelated temporary file, standing in for one
built from source.

`neft-directories' and `neft-program' stay bound for the whole wait,
not just around `neft--start-search'.  The search process outlives that
call, and `neft--process-sentinel' reads both back when it renders a
failure."
  (neft-test--with-pinned-binary-directory
    (let ((script (if downloaded
                      (expand-file-name "neft" (neft--binary-directory-path))
                    (make-temp-file "neft-program" nil ".sh"))))
      (with-temp-file script (insert "#!/bin/sh\n" script-body))
      (set-file-modes script #o755)
      (unwind-protect
          (with-temp-buffer
            (neft-mode)
            (setq neft--query "")
            (neft--render-empty)
            (let ((neft-directories '("/tmp"))
                  (neft-program script))
              (neft--start-search)
              (let ((deadline (+ (float-time) 5)))
                (while (and (< (float-time) deadline)
                            (process-live-p neft--process))
                  (accept-process-output neft--process 0.05))
                (while (and (< (float-time) deadline)
                            (equal (buffer-string) "\n\n"))
                  (accept-process-output nil 0.05)))
              (buffer-string)))
        (unless downloaded
          (delete-file script))))))

(ert-deftest neft-search-failure-shows-stderr-output ()
  (let ((text (neft-test--run-search-with-program
               "echo boom >&2\nexit 3\n")))
    (should (string-match-p "Search failed" text))
    (should (string-match-p "boom" text))))

(ert-deftest neft-search-keeps-stderr-out-of-results-json ()
  (let ((text (neft-test--run-search-with-program
               (concat "echo 'warning: noise' >&2\n"
                       "echo '{\"protocol\":2,\"files\":"
                       "[{\"path\":\"/tmp/a.org\",\"title\":\"alpha\","
                       "\"match_count\":0,\"snippets\":null}]}'\n"))))
    (should (string-match-p "alpha" text))
    (should-not (string-match-p "unreadable output" text))
    (should-not (string-match-p "warning: noise" text))))

(ert-deftest neft-stderr-drain-does-not-block-past-timeout ()
  "A grandchild holding the stderr fd open must not hang the sentinel.
`neft--stderr-drain-timeout' bounds the drain loop, so the sentinel
gives up and force-deletes the stderr pipe well before the
grandchild's 5-second sleep finishes."
  (let ((neft--stderr-drain-timeout 0.2)
        (start (float-time)))
    (let* ((text (neft-test--run-search-with-program
                  (concat "echo boom >&2\n"
                          "(sleep 5 >&2 &)\n"
                          "exit 3\n")))
           (elapsed (- (float-time) start)))
      (should (string-match-p "Search failed" text))
      (should (string-match-p "boom" text))
      (should (< elapsed 3.0)))))

(ert-deftest neft-search-failure-suggests-rebuild-on-unknown-flag ()
  (let ((text (neft-test--run-search-with-program
               (concat "echo 'flag provided but not defined: "
                       "-snippets-when-few' >&2\nexit 2\n"))))
    (should (string-match-p "Search failed" text))
    (should (string-match-p
             "flag provided but not defined: -snippets-when-few" text))
    (should (string-match-p "make build" text))))

(ert-deftest neft-search-failure-suggests-rebuild-on-missing-flag-argument ()
  (let ((text (neft-test--run-search-with-program
               "echo 'flag needs an argument: -root' >&2\nexit 1\n")))
    (should (string-match-p "Search failed" text))
    (should (string-match-p "flag needs an argument: -root" text))
    (should (string-match-p "make build" text))))

(ert-deftest neft-search-failure-suggests-install-for-downloaded-binary ()
  "A stale downloaded executable must be pointed at `neft-install-binary\='.
`neft-rebuild-hint-distinguishes-downloaded-binary' already covers the
two `neft--rebuild-hint' branches on their own; this covers the other
half of the same decision, that a real search failure carries the
downloaded wording all the way into the rendered message."
  (let ((text (neft-test--run-search-with-program
               (concat "echo 'flag provided but not defined: "
                       "-snippets-when-few' >&2\nexit 2\n")
               'downloaded)))
    (should (string-match-p "Search failed" text))
    (should (string-match-p "M-x neft-install-binary" text))
    (should-not (string-match-p "make build" text))))

(ert-deftest neft-search-failure-does-not-suggest-rebuild-for-unrelated-error ()
  (let ((text (neft-test--run-search-with-program
               "echo 'permission denied' >&2\nexit 1\n")))
    (should (string-match-p "Search failed" text))
    (should (string-match-p "permission denied" text))
    (should-not (string-match-p "make build" text))))

(ert-deftest neft-successful-search-does-not-drain-or-leak-stderr-process ()
  "A successful search must not pay a blocking stderr drain, and must
not leak the stderr pipe process either."
  (let ((script (make-temp-file
                 "neft-program" nil ".sh"
                 (concat "#!/bin/sh\n"
                         "echo 'warning: noise' >&2\n"
                         "echo '{\"protocol\":2,\"files\":"
                         "[{\"path\":\"/tmp/a.org\",\"title\":\"alpha\","
                         "\"match_count\":0,\"snippets\":null}]}'\n")))
        (drain-called nil))
    (set-file-modes script #o755)
    (unwind-protect
        (with-temp-buffer
          (neft-mode)
          (setq neft--query "")
          (neft--render-empty)
          (let ((neft-directories '("/tmp"))
                (neft-program script))
            (cl-letf (((symbol-function 'neft--stderr-output)
                       (lambda (&rest _args) (setq drain-called t) "")))
              (neft--start-search)
              (let ((deadline (+ (float-time) 5)))
                (while (and (< (float-time) deadline)
                            (process-live-p neft--process))
                  (accept-process-output neft--process 0.05))
                (while (and (< (float-time) deadline)
                            (equal (buffer-string) "\n\n"))
                  (accept-process-output nil 0.05)))))
          (should (string-match-p "alpha" (buffer-string)))
          (should-not drain-called)
          (let ((stderr (process-get neft--process 'neft-stderr)))
            (should-not (process-live-p stderr))))
      (delete-file script))))

(ert-deftest neft-search-decodes-utf8-output-under-non-utf8-locale ()
  "Explicit `:coding utf-8' on the search processes must win over the
locale-derived `default-process-coding-system', so multibyte titles,
snippet text, and rune-offset match ranges all decode correctly."
  (let ((script (make-temp-file
                 "neft-program" nil ".sh"
                 (concat "#!/bin/sh\n"
                         "echo '{\"protocol\":2,\"files\":"
                         "[{\"path\":\"/tmp/a.org\",\"title\":\"日本語タイトル\","
                         "\"match_count\":1,\"snippets\":[{\"line\":1,"
                         "\"text\":\"検索 test\",\"matches\":"
                         "[{\"start\":0,\"end\":2}]}]}]}'\n"))))
    (set-file-modes script #o755)
    (unwind-protect
        (with-temp-buffer
          (neft-mode)
          (setq neft--query "")
          (neft--render-empty)
          (let ((neft-directories '("/tmp"))
                (neft-program script)
                (default-process-coding-system '(iso-latin-1 . iso-latin-1)))
            (neft--start-search))
          (let ((deadline (+ (float-time) 5)))
            (while (and (< (float-time) deadline)
                        (process-live-p neft--process))
              (accept-process-output neft--process 0.05))
            (while (and (< (float-time) deadline)
                        (equal (buffer-string) "\n\n"))
              (accept-process-output nil 0.05)))
          (should (string-match-p "日本語タイトル" (buffer-string)))
          (goto-char (point-min))
          (should (search-forward "検索" nil t))
          (let ((face (get-text-property (match-beginning 0) 'face)))
            (should (or (eq face 'neft-match-face)
                        (memq 'neft-match-face face)))))
      (delete-file script))))

(defconst neft-test--this-file
  (or load-file-name buffer-file-name)
  "This file's own path, captured while it is being loaded.
`load-file-name' is only bound during the dynamic extent of `load', so
it must be captured here at top level rather than read later from
inside a function.")

(defun neft-test--repo-root ()
  "Locate the repository root from this test file's own location."
  (and neft-test--this-file
       (locate-dominating-file neft-test--this-file "Makefile")))

(ert-deftest neft-real-binary-search-renders-title-tag-and-match ()
  "Run a real search against the actual built `bin/neft' and render its
output through the real Elisp pipeline.  This is the one test that
feeds real Go stdout through the real parser end to end, so schema
drift between the two halves is caught here instead of only at
runtime.  Skips (does not fail) when `bin/neft' has not been built."
  (let* ((root (neft-test--repo-root))
         (binary (and root (expand-file-name "bin/neft" root))))
    (unless (and binary (file-executable-p binary))
      (ert-skip "bin/neft not found or not executable; run `make build' first"))
    (let ((dir (make-temp-file "neft-real-binary" t)))
      (unwind-protect
          (progn
            (with-temp-file
                (expand-file-name "20260101T000000--alpha-note__tag.org" dir)
              (insert "#+title: Alpha Note\n#+filetags: :one:two:\n"
                      "some text with a needle in it\n"))
            (with-temp-file
                (expand-file-name "20260102T000000--beta-note.org" dir)
              (insert "#+title: Beta Note\nno match here\n"))
            (with-temp-buffer
              (neft-mode)
              (setq neft--query "needle")
              (neft--render-empty)
              (let ((neft-directories (list dir))
                    (neft-program binary))
                (neft--start-search))
              (let ((deadline (+ (float-time) 5))
                    (initial (buffer-string)))
                (while (and (< (float-time) deadline)
                            (process-live-p neft--process))
                  (accept-process-output neft--process 0.05))
                (while (and (< (float-time) deadline)
                            (equal (buffer-string) initial))
                  (accept-process-output nil 0.05)))
              (let ((text (buffer-string)))
                (should-not
                 (string-match-p "does not match neft.el protocol" text))
                (should (string-match-p "Alpha Note" text))
                (should (string-match-p "one" text))
                (should (string-match-p "two" text)))
              (goto-char (marker-position neft--query-end))
              (should (search-forward "needle" nil t))
              (let ((face (get-text-property (match-beginning 0) 'face)))
                (should (or (eq face 'neft-match-face)
                            (memq 'neft-match-face face))))))
        (delete-directory dir t)))))

(ert-deftest neft-query-markers-track-end-insertion ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-empty)
    (goto-char (marker-position neft--query-end))
    (insert "kensaku")
    (should (equal neft--query "kensaku"))
    (should (= (marker-position neft--query-end)
               (+ (marker-position neft--query-start) 7)))
    (when neft--timer
      (cancel-timer neft--timer)
      (setq neft--timer nil))))

(ert-deftest neft-query-is-the-only-writable-area ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "abc")
    (neft--render-results
     '((query . "abc")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 1)
                  (snippets . (((line . 1)
                                (text . "abc")
                                (matches . (((start . 0) (end . 3))))))))))))
    ;; point-min is now the query start, and it stays writable.
    (should (= (point-min) (marker-position neft--query-start)))
    (goto-char (point-min))
    (insert "z")
    (should (equal neft--query "zabc"))
    (goto-char (marker-position neft--query-end))
    (insert "d")
    (should (equal neft--query "zabcd"))
    (goto-char (point-min))
    (search-forward "alpha")
    (let ((original (buffer-string)))
      (should-error (insert "x") :type 'text-read-only)
      (should-error (insert "x") :type 'text-read-only)
      (should (equal (buffer-string) original)))
    (goto-char (point-max))
    (let ((original (buffer-string)))
      (should-error (insert "x") :type 'text-read-only)
      (should-error (insert "x") :type 'text-read-only)
      (should (equal (buffer-string) original)))
    (when neft--timer
      (cancel-timer neft--timer)
      (setq neft--timer nil))))

(ert-deftest neft-query-accepts-self-insert-and-dwim-keys ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-empty)
    (goto-char (marker-position neft--query-end))
    (should (eq (key-binding (kbd "k")) 'self-insert-command))
    (insert "ki")
    ;; `g' and `q' are unbound in the query row and reach
    ;; `self-insert-command' through the global map.
    (should (eq (key-binding (kbd "g")) 'self-insert-command))
    (should (eq (key-binding (kbd "q")) 'self-insert-command))
    (let ((last-command-event ?g))
      (call-interactively (key-binding (kbd "g"))))
    (let ((last-command-event ?q))
      (call-interactively (key-binding (kbd "q"))))
    (should (equal neft--query "kigq"))
    (call-interactively #'neft-delete-backward-char)
    (should (equal neft--query "kig"))
    (when neft--timer
      (cancel-timer neft--timer)
      (setq neft--timer nil))))

(ert-deftest neft-after-change-flattens-multiline-insertions ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-empty)
    (goto-char (marker-position neft--query-end))
    (insert "abc\ndef")
    (should (equal neft--query "abc def"))
    (should (equal (buffer-string) "abc def\n\n"))
    (when neft--timer
      (cancel-timer neft--timer)
      (setq neft--timer nil))))

(ert-deftest neft-delete-backward-char-at-query-start-is-noop ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "ab")
    (neft--render-empty)
    (goto-char (marker-position neft--query-start))
    (let ((original (buffer-string)))
      (neft-delete-backward-char)
      (should (equal (buffer-string) original))
      (should (equal neft--query "ab")))))

(ert-deftest neft-standard-motion-commands-cannot-cross-into-prompt ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "abcdef")
    (neft--render-results
     '((query . "abcdef")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 1)
                  (snippets . (((line . 12)
                                (text . "abcdef")
                                (matches . (((start . 0) (end . 6))))))))))))
    (goto-char (marker-position neft--query-end))
    (call-interactively #'move-beginning-of-line)
    (should (= (point) (marker-position neft--query-start)))
    (should (= (point) (point-min)))
    (goto-char (marker-position neft--query-end))
    (ignore-errors (call-interactively #'beginning-of-buffer))
    (should (= (point) (point-min)))
    (goto-char (point-min))
    (ignore-errors (call-interactively #'backward-word))
    (should (= (point) (point-min)))
    (goto-char (point-min))
    (ignore-errors (call-interactively #'backward-char))
    (should (= (point) (point-min)))
    (goto-char (point-min))
    (search-forward "abcdef" nil nil 2)
    (call-interactively #'move-beginning-of-line)
    (should (= (current-column) 0))))

(ert-deftest neft-kill-line-preserves-query-row-newline-at-empty-query ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-results
     '((query . "")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 0)
                  (snippets . nil))))))
    (let ((original (buffer-string)))
      (goto-char (marker-position neft--query-end))
      (neft-kill-line)
      (should (equal (buffer-string) original))
      (should (equal neft--query "")))))

(ert-deftest neft-kill-line-kills-query-text-only ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "abcdef")
    (neft--render-results
     '((query . "abcdef")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 1)
                  (snippets . nil))))))
    (goto-char (+ (marker-position neft--query-start) 2))
    (neft-kill-line)
    (should (equal neft--query "ab"))
    (should (string-match-p "\\`ab\n\nalpha" (buffer-string)))
    (when neft--timer
      (cancel-timer neft--timer)
      (setq neft--timer nil))))

(ert-deftest neft-toggle-case-sensitivity-updates-query-label-and-refreshes ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "needle")
    (neft--render-results
     '((query . "needle")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 1)
                  (snippets . nil))))))
    (let ((refreshes 0))
      (cl-letf (((symbol-function 'neft-refresh)
                 (lambda () (cl-incf refreshes)))
                ((symbol-function 'message)
                 (lambda (&rest _args) nil)))
        (neft-toggle-case-sensitivity)
        (should neft-case-sensitive)
        (should (= refreshes 1))
        (should (string-prefix-p "Search[S]: "
                                 (overlay-get neft--prompt-overlay 'before-string)))
        (should-not (string-match-p "Search\\[" (buffer-string)))
        (neft-toggle-case-sensitivity)
        (should-not neft-case-sensitive)
        (should (= refreshes 2))
        (should (string-prefix-p "Search[i]: "
                                 (overlay-get neft--prompt-overlay 'before-string)))
        (should-not (string-match-p "Search\\[" (buffer-string)))))))

(ert-deftest neft-file-navigation-moves-forward-by-file ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "needle")
    (neft--render-results
     '((query . "needle")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 1)
                  (snippets . (((line . 1)
                                (text . "needle")
                                (matches . (((start . 0) (end . 6))))))))
                 ((path . "/tmp/b.org")
                  (title . "beta")
                  (match_count . 1)
                  (snippets . nil))))))
    (goto-char (marker-position neft--query-end))
    (neft-next-file)
    (should (looking-at-p "alpha"))
    (neft-next-file)
    (should (looking-at-p "beta"))
    (let ((last-file (point)))
      (neft-next-file)
      (should (= (point) last-file)))))

(ert-deftest neft-file-navigation-moves-backward-by-file ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "needle")
    (neft--render-results
     '((query . "needle")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 1)
                  (snippets . nil))
                 ((path . "/tmp/b.org")
                  (title . "beta")
                  (match_count . 1)
                  (snippets . (((line . 1)
                                (text . "needle")
                                (matches . (((start . 0) (end . 6))))))))))))
    (goto-char (point-min))
    (search-forward "needle" nil nil 2)
    (neft-previous-file)
    (should (looking-at-p "beta"))
    (neft-previous-file)
    (should (looking-at-p "alpha"))
    (let ((first-file (point)))
      (neft-previous-file)
      (should (= (point) first-file)))))

(ert-deftest neft-mode-disables-completion-preview ()
  (with-temp-buffer
    (when (fboundp 'completion-preview-mode)
      (completion-preview-mode 1))
    (neft-mode)
    (should (null completion-at-point-functions))
    (when (boundp 'completion-preview-mode)
      (should-not completion-preview-mode))))

(ert-deftest neft-restores-window-configuration-on-quit ()
  (let ((left (get-buffer-create " *neft-test-left*"))
        (right (get-buffer-create " *neft-test-right*"))
        (neft-buffer (get-buffer-create "*neft*"))
        (neft-restore-window-configuration t))
    (unwind-protect
        (progn
          (delete-other-windows)
          (switch-to-buffer left)
          (split-window-right)
          (other-window 1)
          (switch-to-buffer right)
          (other-window -1)
          (cl-letf (((symbol-function 'neft-refresh) #'ignore))
            (neft))
          (should (= (length (window-list)) 1))
          (should (eq (current-buffer) neft-buffer))
          (neft-quit)
          (should (= (length (window-list)) 2))
          (should (get-buffer-window left))
          (should (get-buffer-window right)))
      (when (get-buffer "*neft*")
        (kill-buffer "*neft*"))
      (kill-buffer left)
      (kill-buffer right)
      (delete-other-windows))))

(ert-deftest neft-restores-window-configuration-on-buffer-kill ()
  (let ((left (get-buffer-create " *neft-test-left*"))
        (right (get-buffer-create " *neft-test-right*"))
        (neft-restore-window-configuration t))
    (unwind-protect
        (progn
          (delete-other-windows)
          (switch-to-buffer left)
          (split-window-right)
          (other-window 1)
          (switch-to-buffer right)
          (other-window -1)
          (cl-letf (((symbol-function 'neft-refresh) #'ignore))
            (neft))
          (should (= (length (window-list)) 1))
          (kill-buffer "*neft*")
          (should (= (length (window-list)) 2))
          (should (get-buffer-window left))
          (should (get-buffer-window right)))
      (when (get-buffer "*neft*")
        (kill-buffer "*neft*"))
      (kill-buffer left)
      (kill-buffer right)
      (delete-other-windows))))

(ert-deftest neft-render-results-preserves-query-point-offset ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "abcdef")
    (neft--render-empty)
    (goto-char (+ (marker-position neft--query-start) 2))
    (neft--render-results
     '((query . "abcdef")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 1)
                  (snippets . nil))))))
    (should (= (point)
               (+ (marker-position neft--query-start) 2)))))

(defconst neft-test--two-file-results
  '((query . "needle")
    (files . (((path . "/tmp/a.org")
               (title . "alpha")
               (match_count . 2)
               (snippets . (((line . 3)
                             (text . "first needle")
                             (matches . (((start . 6) (end . 12)))))
                            ((line . 7)
                             (text . "second needle")
                             (matches . (((start . 7) (end . 13))))))))
              ((path . "/tmp/b.org")
               (title . "beta")
               (match_count . 1)
               (snippets . (((line . 5)
                             (text . "third needle")
                             (matches . (((start . 6) (end . 12)))))))))))
  "Rendered results shared by the point-restore tests.")

(ert-deftest neft-render-results-restores-point-to-previous-snippet ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "needle")
    (neft--render-results neft-test--two-file-results)
    (goto-char (point-min))
    (search-forward "third needle")
    (goto-char (match-beginning 0))
    (neft--render-results neft-test--two-file-results)
    (should (equal (get-text-property (point) 'neft-path) "/tmp/b.org"))
    (should (equal (get-text-property (point) 'neft-line) 5))))

(ert-deftest neft-render-results-restores-point-to-previous-file-heading ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "needle")
    (neft--render-results neft-test--two-file-results)
    (goto-char (point-min))
    (search-forward "beta")
    (goto-char (match-beginning 0))
    (neft--render-results neft-test--two-file-results)
    (should (equal (get-text-property (point) 'neft-path) "/tmp/b.org"))
    (should (equal (get-text-property (point) 'neft-line) 1))))

(ert-deftest neft-render-results-moves-point-to-query-end-when-result-vanishes ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "needle")
    (neft--render-results neft-test--two-file-results)
    (goto-char (point-min))
    (search-forward "third needle")
    (goto-char (match-beginning 0))
    (neft--render-results
     '((query . "needle")
       (files . (((path . "/tmp/a.org")
                  (title . "alpha")
                  (match_count . 1)
                  (snippets . nil))))))
    (should (= (point) (marker-position neft--query-end)))))

(ert-deftest neft-start-search-invalidates-killed-process-before-sentinel ()
  (with-temp-buffer
    (neft-mode)
    (let ((neft-directories '("/tmp"))
          (neft-program (executable-find "sleep"))
          (started-generations nil))
      (let ((original-make-process (symbol-function 'make-process)))
        (cl-letf (((symbol-function 'make-process)
                   (lambda (&rest _args)
                     (let ((process (funcall original-make-process
                                             :name "neft-test-sleep"
                                             :buffer nil
                                             :command '("sleep" "5"))))
                       (push neft--generation started-generations)
                       process))))
          (neft--start-search)
          (let ((first-process neft--process)
                (first-generation neft--generation))
            (neft--start-search)
            (should (> neft--generation first-generation))
            (should-not (process-live-p first-process))
            (should (equal (nreverse started-generations) '(1 2)))
            (when (process-live-p neft--process)
              (delete-process neft--process))))))))

(ert-deftest neft-open-result-visits-file-line ()
  (let ((file (make-temp-file "neft" nil ".org" "one\ntwo\nthree\n")))
    (unwind-protect
        (with-temp-buffer
          (neft-mode)
          (let ((inhibit-read-only t))
            (insert (propertize "result" 'neft-path file 'neft-line 2)))
          (goto-char (point-min))
          (neft-open-result)
          (should (equal (buffer-file-name) file))
          (should (= (line-number-at-pos) 2))
          (kill-buffer))
      (ignore-errors (delete-file file)))))

(ert-deftest neft-platform-slug-detects-linux-amd64 ()
  (let ((system-type 'gnu/linux)
        (system-configuration "x86_64-pc-linux-gnu"))
    (should (equal (neft--platform-slug) "linux-amd64"))))

(ert-deftest neft-platform-slug-detects-linux-arm64 ()
  (let ((system-type 'gnu/linux)
        (system-configuration "aarch64-unknown-linux-gnu"))
    (should (equal (neft--platform-slug) "linux-arm64"))))

(ert-deftest neft-platform-slug-errors-on-unsupported-system ()
  (let ((system-type 'darwin)
        (system-configuration "aarch64-apple-darwin"))
    (should-error (neft--platform-slug) :type 'user-error)))

(ert-deftest neft-wsl-routes-only-windows-drives ()
  (let ((system-type 'gnu/linux)
        (neft--wsl-p t)
        (neft-program "neft")
        (neft-wsl-windows-program "neft.exe")
        (neft-directories '("/win/c/資料 one/" "/win/d/two.org")))
    (cl-letf (((symbol-function 'executable-find) (lambda (_) "wslpath"))
              ((symbol-function 'neft--command-line)
               (lambda (_program _mode root)
                 (cdr (assoc root '(("/win/c/資料 one" . "C:/資料 one")
                                    ("/win/d/two.org" . "D:/two.org")
                                    ("/home/user" . "//wsl.localhost/distro/home/user")))))))
      (let ((neft--wsl-roots (neft--wsl-root-map)))
        (should (equal (neft--binary-name) "neft.exe"))
        (should (member "--root=C:/資料 one" (neft--process-args "検索")))
        (should (equal (neft--local-result-path "C:\\資料 one\\test.org" neft--wsl-roots)
                       "/win/c/資料 one/test.org"))
        (should (equal (neft--local-result-path "D:\\two.org" neft--wsl-roots)
                       "/win/d/two.org")))
      (let ((neft-program "/usr/bin/neft")) (should-not (neft--wsl-root-map)))
      (let ((neft-wsl-windows-program nil)) (should-not (neft--wsl-root-map)))
      (push "/home/user" neft-directories)
      (should-not (neft--wsl-root-map)))))

(ert-deftest neft-windows-release-asset ()
  (let ((system-type 'windows-nt)
        (system-configuration "x86_64-w64-mingw32")
        (neft--package-version-cache "1.2.3"))
    (should (equal (neft--asset-basename) "neft-v1.2.3-windows-amd64"))
    (should (equal (neft--binary-name) "neft.exe"))))

(ert-deftest neft-native-windows-checks-stdin-capability ()
  (let ((system-type 'windows-nt)
        (probe (list (cons 'protocol neft--protocol-version))))
    (should-not (neft--probe-compatible-p probe))
    (should (neft--probe-compatible-p (cons '(args_stdin . t) probe)))
    (let ((system-type 'gnu/linux))
      (should (neft--probe-compatible-p probe)))))

(ert-deftest neft-asset-url-matches-release-template ()
  (let ((neft--package-version-cache "1.2.3")
        (neft-download-base-url
         "https://github.com/nekomimist/neft/releases/download/")
        (system-type 'gnu/linux)
        (system-configuration "x86_64-pc-linux-gnu"))
    (should (equal (neft--asset-url)
                   (concat "https://github.com/nekomimist/neft/releases/"
                           "download/v1.2.3/neft-v1.2.3-linux-amd64.tar.gz")))
    (should (equal (neft--asset-url ".sha256")
                   (concat "https://github.com/nekomimist/neft/releases/"
                           "download/v1.2.3/neft-v1.2.3-linux-amd64.tar.gz"
                           ".sha256")))))

(ert-deftest neft-version-probe-parses-json-output ()
  (let ((neft--version-probe-cache (make-hash-table :test 'equal))
        (script (make-temp-file
                 "neft-version-probe" nil ".sh"
                 (concat "#!/bin/sh\n"
                         "echo '{\"version\":\"v0.1.0\",\"protocol\":2}'\n"))))
    (set-file-modes script #o755)
    (unwind-protect
        (let ((probe (neft--version-probe script)))
          (should (equal (alist-get 'version probe) "v0.1.0"))
          (should (equal (alist-get 'protocol probe) 2)))
      (delete-file script))))

(ert-deftest neft-version-probe-returns-nil-on-nonzero-exit ()
  (let ((neft--version-probe-cache (make-hash-table :test 'equal))
        (script (make-temp-file "neft-version-probe" nil ".sh"
                                "#!/bin/sh\nexit 1\n")))
    (set-file-modes script #o755)
    (unwind-protect
        (should-not (neft--version-probe script))
      (delete-file script))))

(ert-deftest neft-version-probe-shells-out-only-once-per-program ()
  (let ((neft--version-probe-cache (make-hash-table :test 'equal))
        (script (make-temp-file
                 "neft-version-probe" nil ".sh"
                 (concat "#!/bin/sh\n"
                         "echo '{\"version\":\"v0.1.0\",\"protocol\":2}'\n")))
        (calls 0))
    (set-file-modes script #o755)
    (unwind-protect
        (let ((original (symbol-function 'call-process)))
          (cl-letf (((symbol-function 'call-process)
                     (lambda (&rest args)
                       (cl-incf calls)
                       (apply original args))))
            (neft--version-probe script)
            (neft--version-probe script)
            (should (= calls 1))))
      (delete-file script))))

(ert-deftest neft-verify-checksum-accepts-matching-hash ()
  (let ((file (make-temp-file "neft-checksum" nil ".bin")))
    (unwind-protect
        (progn
          (with-temp-file file (insert "hello world"))
          (let ((hash (with-temp-buffer
                        (insert-file-contents-literally file)
                        (secure-hash 'sha256 (current-buffer)))))
            (neft--verify-checksum file hash)
            (neft--verify-checksum file (upcase hash))))
      (delete-file file))))

(ert-deftest neft-verify-checksum-rejects-mismatched-hash ()
  (let ((file (make-temp-file "neft-checksum" nil ".bin")))
    (unwind-protect
        (progn
          (with-temp-file file (insert "hello world"))
          (should-error (neft--verify-checksum file (make-string 64 ?0))
                        :type 'user-error))
      (delete-file file))))

(ert-deftest neft-extract-tarball-installs-executable ()
  (let* ((src-dir (make-temp-file "neft-extract-src" t))
         (dest-dir (expand-file-name "dest" src-dir))
         (archive (expand-file-name "neft.tar.gz" src-dir))
         (bin (expand-file-name "neft" src-dir)))
    (unwind-protect
        (progn
          (with-temp-file bin (insert "#!/bin/sh\necho hi\n"))
          (set-file-modes bin #o755)
          (let ((default-directory (file-name-as-directory src-dir)))
            (should (= 0 (call-process "tar" nil nil nil "-czf" archive "neft"))))
          (let ((result (neft--extract-tarball archive dest-dir)))
            (should (equal result (expand-file-name "neft" dest-dir)))
            (should (file-executable-p result))))
      (delete-directory src-dir t))))

(ert-deftest neft-extract-tarball-expands-destination-directory ()
  (let* ((home (make-temp-file "neft-extract-home" t))
         (process-environment (cons (concat "HOME=" home) process-environment))
         (neft-binary-directory "~/neft-test/bin/")
         (arguments nil))
    (unwind-protect
        (cl-letf (((symbol-function 'call-process)
                   (lambda (&rest args)
                     (setq arguments args)
                     (with-temp-file (expand-file-name "neft" (nth 7 args))
                       (insert "#!/bin/sh\n"))
                     0)))
          (let ((result (neft--extract-tarball "~/neft-test.tar.gz"
                                                neft-binary-directory)))
            (should (file-name-absolute-p (nth 7 arguments)))
            (should-not (string-prefix-p "~/" (nth 7 arguments)))
            (should (file-name-absolute-p (nth 5 arguments)))
            (should-not (string-prefix-p "~/" (nth 5 arguments)))
            (should (file-executable-p result))))
      (delete-directory home t))))

(cl-defun neft-test--make-fixture-tarball (fixture-dir &optional (name "neft"))
  "Build a fixture archive containing NAME under FIXTURE-DIR."
  (let ((bin (expand-file-name name fixture-dir))
        (archive (expand-file-name (concat name ".tar.gz") fixture-dir)))
    (with-temp-file bin (insert "#!/bin/sh\necho hi\n"))
    (set-file-modes bin #o755)
    (let ((default-directory (file-name-as-directory fixture-dir)))
      (should (= 0 (call-process "tar" nil nil nil "-czf" archive name))))
    archive))

(ert-deftest neft-install-binary-installs-verified-executable ()
  (let* ((fixture-dir (make-temp-file "neft-install-fixture" t))
         (archive (neft-test--make-fixture-tarball fixture-dir))
         (neft-binary-directory (expand-file-name "install" fixture-dir))
         (neft--version-probe-cache (make-hash-table :test 'equal))
         (neft--binary-verified (make-hash-table :test 'equal))
         (neft--package-version-cache "1.2.3")
         (system-type 'gnu/linux)
         (system-configuration "x86_64-pc-linux-gnu"))
    (unwind-protect
        (let* ((hash (with-temp-buffer
                       (insert-file-contents-literally archive)
                       (secure-hash 'sha256 (current-buffer))))
               (checksum-line (format "%s  neft-v1.2.3-linux-amd64.tar.gz\n" hash)))
          (cl-letf (((symbol-function 'neft--download-file)
                     (lambda (url dest)
                       (if (string-suffix-p ".sha256" url)
                           (with-temp-file dest (insert checksum-line))
                         (copy-file archive dest t)))))
            (neft-install-binary))
          (let ((installed (expand-file-name "neft" neft-binary-directory)))
            (should (file-executable-p installed))))
      (delete-directory fixture-dir t))))

(ert-deftest neft-wsl-install-both-binaries ()
  (let* ((dir (make-temp-file "neft-wsl-install" t))
         (neft--wsl-p t)
         (system-type 'gnu/linux)
         (system-configuration "x86_64-pc-linux-gnu")
         (neft-directories nil)
         (neft-wsl-windows-program "neft.exe")
         (neft-binary-directory (expand-file-name "linux" dir))
         (neft-wsl-binary-directory (expand-file-name "windows" dir))
         (neft--package-version-cache "1.2.3")
         (neft-download-base-url "https://example.invalid/")
         (linux (neft-test--make-fixture-tarball dir))
         (windows (neft-test--make-fixture-tarball dir "neft.exe")))
    (unwind-protect
        (cl-letf (((symbol-function 'y-or-n-p)
                   (lambda (prompt) (should (string-match-p "Windows" prompt)) t))
                  ((symbol-function 'neft--download-file)
                   (lambda (url dest)
                     (let* ((name (file-name-nondirectory (string-remove-suffix ".sha256" url)))
                            (archive (pcase name
                                       ("neft-v1.2.3-linux-amd64.tar.gz" linux)
                                       ("neft-v1.2.3-windows-amd64.tar.gz" windows)
                                       (_ (ert-fail url)))))
                       (if (string-suffix-p ".sha256" url)
                           (with-temp-file dest
                             (insert (with-temp-buffer
                                       (insert-file-contents-literally archive)
                                       (secure-hash 'sha256 (current-buffer)))))
                         (copy-file archive dest))))))
          (call-interactively #'neft-install-binary)
          (should (file-executable-p (expand-file-name "neft" neft-binary-directory)))
          (should (file-executable-p (expand-file-name "neft.exe" neft-wsl-binary-directory))))
      (delete-directory dir t))))

(ert-deftest neft-wsl-install-offers-linux-after-windows ()
  (let ((neft--wsl-p t)
        (system-type 'gnu/linux)
        (neft-wsl-windows-program "neft.exe")
        answer installs prompts)
    (cl-letf (((symbol-function 'neft--wsl-root-map) (lambda () '(("/mnt/c" . "C:/"))))
              ((symbol-function 'neft--install-for-system) (lambda (os) (push os installs)))
              ((symbol-function 'y-or-n-p) (lambda (prompt) (push prompt prompts) answer)))
      (call-interactively #'neft-install-binary)
      (should (equal installs '(windows-nt)))
      (should (string-match-p "Linux" (car prompts)))
      (setq answer t installs nil)
      (call-interactively #'neft-install-binary)
      (should (equal (reverse installs) '(windows-nt gnu/linux)))
      (setq prompts nil installs nil)
      (neft-install-binary)
      (should (equal installs '(windows-nt)))
      (should-not prompts))))

(ert-deftest neft-install-binary-signals-on-checksum-mismatch ()
  (let* ((fixture-dir (make-temp-file "neft-install-fixture" t))
         (archive (neft-test--make-fixture-tarball fixture-dir))
         (neft-binary-directory (expand-file-name "install" fixture-dir))
         (neft--version-probe-cache (make-hash-table :test 'equal))
         (neft--binary-verified (make-hash-table :test 'equal))
         (neft--package-version-cache "1.2.3")
         (system-type 'gnu/linux)
         (system-configuration "x86_64-pc-linux-gnu"))
    (unwind-protect
        (progn
          (cl-letf (((symbol-function 'neft--download-file)
                     (lambda (url dest)
                       (if (string-suffix-p ".sha256" url)
                           (with-temp-file dest
                             (insert (make-string 64 ?0) "  bogus\n"))
                         (copy-file archive dest t)))))
            (should-error (neft-install-binary) :type 'user-error))
          (should-not (file-exists-p (expand-file-name "neft" neft-binary-directory))))
      (delete-directory fixture-dir t))))

(ert-deftest neft-resolve-program-prefers-absolute-executable ()
  (let* ((dir (make-temp-file "neft-resolve" t))
         (explicit (expand-file-name "explicit-neft" dir))
         (downloaded-dir (expand-file-name "bin" dir))
         (downloaded (expand-file-name "neft" downloaded-dir)))
    (unwind-protect
        (progn
          (make-directory downloaded-dir t)
          (with-temp-file explicit (insert "#!/bin/sh\n"))
          (set-file-modes explicit #o755)
          (with-temp-file downloaded (insert "#!/bin/sh\n"))
          (set-file-modes downloaded #o755)
          (let ((neft-program explicit)
                (neft-binary-directory downloaded-dir))
            (should (equal (neft--resolve-program) explicit))))
      (delete-directory dir t))))

(ert-deftest neft-resolve-program-prefers-downloaded-copy-over-path ()
  (let* ((dir (make-temp-file "neft-resolve" t))
         (downloaded-dir (expand-file-name "bin" dir))
         (downloaded (expand-file-name "neft" downloaded-dir))
         (old-dir (expand-file-name "old-bin" dir))
         (old (expand-file-name "neft" old-dir)))
    (unwind-protect
        (progn
          (make-directory downloaded-dir t)
          (make-directory old-dir t)
          (with-temp-file downloaded (insert "#!/bin/sh\n"))
          (set-file-modes downloaded #o755)
          (with-temp-file old (insert "#!/bin/sh\n"))
          (set-file-modes old #o755)
          (let ((neft-program "neft")
                (neft-binary-directory downloaded-dir)
                (exec-path (cons old-dir exec-path)))
            (should (equal (neft--resolve-program) downloaded))))
      (delete-directory dir t))))

(ert-deftest neft-rebuild-hint-distinguishes-downloaded-binary ()
  (let* ((dir (make-temp-file "neft-rebuild-hint" t))
         (downloaded-dir (expand-file-name "bin" dir))
         (downloaded (expand-file-name "neft" downloaded-dir))
         (other (make-temp-file "neft-other" nil ".sh" "#!/bin/sh\n")))
    (unwind-protect
        (progn
          (make-directory downloaded-dir t)
          (with-temp-file downloaded (insert "#!/bin/sh\n"))
          (set-file-modes downloaded #o755)
          (set-file-modes other #o755)
          (let ((neft-program downloaded)
                (neft-binary-directory downloaded-dir))
            (should (equal (neft--rebuild-hint)
                           "Run `M-x neft-install-binary' to fetch a matching build.")))
          (let ((neft-program other)
                (neft-binary-directory downloaded-dir))
            (should (equal (neft--rebuild-hint)
                           "Rebuild the executable (make build) and check `neft-program'."))))
      (delete-directory dir t)
      (delete-file other))))

(ert-deftest neft-ensure-binary-skips-prompt-when-already-verified ()
  (let* ((script (make-temp-file "neft-ensure" nil ".sh" "#!/bin/sh\n"))
         (neft--binary-verified (make-hash-table :test 'equal))
         (neft--version-probe-cache (make-hash-table :test 'equal)))
    (set-file-modes script #o755)
    (unwind-protect
        (progn
          (puthash script t neft--binary-verified)
          (let ((neft-program script)
                (neft-auto-download-binary 'ask))
            (cl-letf (((symbol-function 'y-or-n-p)
                       (lambda (&rest _args) (error "should not prompt"))))
              (should (neft--ensure-binary)))))
      (delete-file script))))

(ert-deftest neft-ensure-binary-always-installs-without-prompting ()
  (let ((neft--binary-verified (make-hash-table :test 'equal))
        (neft--version-probe-cache (make-hash-table :test 'equal))
        (neft-program "neft-missing-xyz")
        (neft-auto-download-binary 'always)
        (installed nil))
    (cl-letf (((symbol-function 'y-or-n-p)
               (lambda (&rest _args) (error "should not prompt")))
              ((symbol-function 'neft-install-binary)
               (lambda () (setq installed t)))
              ((symbol-function 'neft--resolve-program)
               (lambda () nil))
              ((symbol-function 'message) (lambda (&rest _args) nil)))
      (neft--ensure-binary)
      (should installed))))

(ert-deftest neft-render-results-preserves-the-query-row ()
  "A re-render must not disturb line 1 in any way.
An input method keeps its un-committed state there as buffer text plus
markers and overlays, so the row, and everything hanging off it, has to
survive a render that redraws the results below it."
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-empty)
    (goto-char (marker-position neft--query-end))
    (insert "kensaku")
    (should (equal neft--query "kensaku"))
    (let* ((query-start (marker-position neft--query-start))
           (query-end (marker-position neft--query-end))
           (composing-marker (copy-marker (+ query-start 3)))
           (composing-overlay (make-overlay (+ query-start 3) query-end)))
      (overlay-put composing-overlay 'neft-test-composing t)
      (neft--render-results neft-test--two-file-results)
      (should (equal (buffer-substring-no-properties
                      (marker-position neft--query-start)
                      (marker-position neft--query-end))
                     "kensaku"))
      (should (= (marker-position neft--query-start) query-start))
      (should (= (marker-position neft--query-end) query-end))
      (should (= (marker-position composing-marker) (+ query-start 3)))
      (should (eq (overlay-buffer composing-overlay) (current-buffer)))
      (should (= (overlay-start composing-overlay) (+ query-start 3)))
      (should (= (overlay-end composing-overlay) query-end))
      (should (string-match-p "\\`kensaku\n\nalpha" (buffer-string))))
    (when neft--timer
      (cancel-timer neft--timer)
      (setq neft--timer nil))))

(ert-deftest neft-render-message-preserves-the-query-row ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-empty)
    (goto-char (marker-position neft--query-end))
    (insert "kensaku")
    (let ((query-start (marker-position neft--query-start))
          (query-end (marker-position neft--query-end)))
      (neft--render-message "Search failed: boom")
      (should (equal (buffer-substring-no-properties
                      (marker-position neft--query-start)
                      (marker-position neft--query-end))
                     "kensaku"))
      (should (= (marker-position neft--query-start) query-start))
      (should (= (marker-position neft--query-end) query-end))
      (should (string-match-p "Search failed: boom" (buffer-string))))
    (when neft--timer
      (cancel-timer neft--timer)
      (setq neft--timer nil))))

(ert-deftest neft-render-results-does-not-move-point-in-the-query-row ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--render-empty)
    (goto-char (marker-position neft--query-end))
    (insert "kensaku")
    (goto-char (+ (marker-position neft--query-start) 3))
    (let ((origin (point)))
      (neft--render-results neft-test--two-file-results)
      (should (= (point) origin))
      (neft--render-message "Search failed: boom")
      (should (= (point) origin)))
    (when neft--timer
      (cancel-timer neft--timer)
      (setq neft--timer nil))))

(defvar neft-test--composing nil
  "Stand-in for an input method's \"composition in progress\" flag.
Listed in `neft-input-method-composition-variables' by the tests below
so they do not depend on quail, SKK, or mozc being installed.")

(ert-deftest neft-input-method-composing-p-reads-listed-variables ()
  (let ((neft-input-method-composition-variables '(neft-test--composing))
        (neft-input-method-composing-functions nil))
    (let ((neft-test--composing nil))
      (should-not (neft--input-method-composing-p)))
    (let ((neft-test--composing t))
      (should (neft--input-method-composing-p)))))

(ert-deftest neft-input-method-composing-p-ignores-unbound-variables ()
  (let ((neft-input-method-composition-variables
         '(neft-test--never-bound-input-method-flag))
        (neft-input-method-composing-functions nil))
    (should-not (boundp 'neft-test--never-bound-input-method-flag))
    (should-not (neft--input-method-composing-p))))

(ert-deftest neft-input-method-composing-p-calls-listed-functions ()
  (let ((neft-input-method-composition-variables nil))
    (let ((neft-input-method-composing-functions (list #'ignore)))
      (should-not (neft--input-method-composing-p)))
    (let ((neft-input-method-composing-functions
           (list #'ignore (lambda () t))))
      (should (neft--input-method-composing-p)))))

(ert-deftest neft-schedule-search-defers-until-composition-ends ()
  "The debounce timer must re-arm, not search, while composing.
The search is deferred rather than dropped, so it runs on the first
tick after the input method commits its text."
  (with-temp-buffer
    (neft-mode)
    (let ((neft-input-method-composition-variables '(neft-test--composing))
          (neft-input-method-composing-functions nil)
          (neft-test--composing t)
          (armed 0)
          (searches 0)
          (fire nil))
      (cl-letf (((symbol-function 'run-at-time)
                 (lambda (_secs _repeat function &rest args)
                   (cl-incf armed)
                   (setq fire (lambda () (apply function args)))
                   'neft-test-timer))
                ((symbol-function 'cancel-timer) #'ignore)
                ((symbol-function 'neft--start-search)
                 (lambda () (cl-incf searches))))
        (neft--schedule-search)
        (should (= armed 1))
        (should (= searches 0))
        (funcall fire)
        (should (= searches 0))
        (should (= armed 2))
        (funcall fire)
        (should (= searches 0))
        (should (= armed 3))
        (setq neft-test--composing nil)
        (funcall fire)
        (should (= searches 1))
        (should (= armed 3)))
      (setq neft--timer nil))))

(ert-deftest neft-query-row-lets-printable-keys-fall-through ()
  "`g' and `q' must be unbound in the query row and bound below it.
`key-binding' is used rather than `lookup-key' because only the former
honours the `menu-item' `:filter' the bindings are built from."
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "needle")
    (neft--render-results neft-test--two-file-results)
    (goto-char (marker-position neft--query-end))
    (should (eq (key-binding (kbd "g")) 'self-insert-command))
    (should (eq (key-binding (kbd "q")) 'self-insert-command))
    (goto-char (point-min))
    (search-forward "alpha")
    (goto-char (match-beginning 0))
    (should (eq (key-binding (kbd "g")) 'neft-refresh))
    (should (eq (key-binding (kbd "q")) 'neft-quit))))

(ert-deftest neft-query-row-hands-return-to-a-composing-input-method ()
  "RET must reach `newline' while an input method is composing.
An input method may implement its confirm key as advice on `newline'
rather than as a keymap entry -- ddskk does exactly that for
`skk-egg-like-newline' -- so RET has to be unbound in `neft-mode-map'
for the duration of a composition.  Everywhere else it stays
`neft-return-dwim'."
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "needle")
    (neft--render-results neft-test--two-file-results)
    (let ((neft-input-method-composition-variables '(neft-test--composing))
          (neft-input-method-composing-functions nil))
      (goto-char (marker-position neft--query-end))
      (let ((neft-test--composing nil))
        (should (eq (key-binding (kbd "RET")) 'neft-return-dwim)))
      (let ((neft-test--composing t))
        (should (eq (key-binding (kbd "RET")) 'newline)))
      ;; The filter also requires point to be in the query row, so a
      ;; composition elsewhere must not disarm RET over a result.
      (goto-char (point-min))
      (search-forward "alpha")
      (goto-char (match-beginning 0))
      (let ((neft-test--composing t))
        (should (eq (key-binding (kbd "RET")) 'neft-return-dwim)))
      (let ((neft-test--composing nil))
        (should (eq (key-binding (kbd "RET")) 'neft-return-dwim))))))

(provide 'neft-test)

;;; neft-test.el ends here
