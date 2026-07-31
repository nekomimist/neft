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

(ert-deftest neft-handle-output-rejects-protocol-mismatch ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--handle-output "{\"protocol\":999,\"query\":\"\",\"files\":[]}")
    (should (string-match-p "protocol 999" (buffer-string)))
    (should (string-match-p "make build" (buffer-string)))
    (should-not neft--results)))

(ert-deftest neft-handle-output-rejects-missing-protocol ()
  (with-temp-buffer
    (neft-mode)
    (setq neft--query "")
    (neft--handle-output "{\"query\":\"\",\"files\":[]}")
    (should (string-match-p "protocol missing" (buffer-string)))
    (should-not neft--results)))

(defun neft-test--run-search-with-program (script-body)
  "Run a neft search against a shell script with SCRIPT-BODY, return buffer text."
  (let ((script (make-temp-file "neft-program" nil ".sh"
                                (concat "#!/bin/sh\n" script-body))))
    (set-file-modes script #o755)
    (unwind-protect
        (with-temp-buffer
          (neft-mode)
          (setq neft--query "")
          (neft--render-empty)
          (let ((neft-directories '("/tmp"))
                (neft-program script))
            (neft--start-search))
          (let ((deadline (+ (float-time) 5)))
            (while (and (< (float-time) deadline)
                        (process-live-p neft--process))
              (accept-process-output neft--process 0.05))
            (while (and (< (float-time) deadline)
                        (equal (buffer-string) "\n\n"))
              (accept-process-output nil 0.05)))
          (buffer-string))
      (delete-file script))))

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
    (call-interactively #'neft-refresh-or-insert)
    (call-interactively #'neft-quit-or-insert)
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

(provide 'neft-test)

;;; neft-test.el ends here
