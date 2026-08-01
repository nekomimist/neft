.PHONY: test test-go test-el lint build clean

EMACS ?= emacs
GO ?= go
VERSION ?= $(shell git describe --tags --always --dirty 2>/dev/null || echo dev)

test: test-go test-el

test-go:
	$(GO) test ./...

test-el:
	$(EMACS) -Q --batch -L . -L test -l test/neft-test.el -f ert-run-tests-batch-and-exit

# checkdoc-file never sets a non-zero exit status on its own (it only
# prints), so the checkdoc step below advises checkdoc-error to record
# whether anything was reported and calls kill-emacs 1 itself when so.
lint:
	$(EMACS) -Q --batch -L . \
	  --eval '(setq byte-compile-error-on-warn t)' \
	  -f batch-byte-compile neft.el
	rm -f neft.elc
	$(EMACS) -Q --batch -L . --eval '(progn (require (quote checkdoc)) (defvar neft--checkdoc-found nil) (advice-add (quote checkdoc-error) :after (lambda (&rest _) (setq neft--checkdoc-found t))) (checkdoc-file "neft.el") (when neft--checkdoc-found (kill-emacs 1)))'
	$(EMACS) -Q --batch -L . --eval '(progn (require (quote package)) (add-to-list (quote package-archives) (quote ("melpa" . "https://melpa.org/packages/")) t) (package-initialize) (unless (package-installed-p (quote package-lint)) (package-refresh-contents) (package-install (quote package-lint))) (require (quote package-lint)))' -f package-lint-batch-and-exit neft.el

build:
	$(GO) build -buildvcs=false -ldflags "-X github.com/nekomimist/neft/internal/version.Version=$(VERSION)" -o bin/neft ./cmd/neft

clean:
	rm -rf bin
