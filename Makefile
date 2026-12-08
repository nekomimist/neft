.PHONY: test test-go test-el lint build build-windows clean

EMACS ?= emacs
GO ?= go
VERSION ?= $(shell git describe --tags --always --dirty 2>/dev/null || echo dev)

test: test-go test-el

test-go:
	$(GO) test ./...

test-el:
	$(EMACS) -Q --batch -L . -L test -l test/neft-test.el -f ert-run-tests-batch-and-exit

# package-lint objects to the deliberate C-h -> `neft-delete-backward-char'
# binding in `neft-mode-map'.  C-h as backspace is a long-standing Emacs
# habit and the binding is intentional, so that one finding is allowed
# through; every other package-lint finding still fails the target.
PACKAGE_LINT_ALLOW = This key sequence is reserved

# checkdoc-file never sets a non-zero exit status on its own (it only
# prints), so the checkdoc step below advises checkdoc-error to record
# whether anything was reported and calls kill-emacs 1 itself when so.
lint:
	$(EMACS) -Q --batch -L . \
	  --eval '(setq byte-compile-error-on-warn t)' \
	  -f batch-byte-compile neft.el
	rm -f neft.elc
	$(EMACS) -Q --batch -L . --eval '(progn (require (quote checkdoc)) (defvar neft--checkdoc-found nil) (advice-add (quote checkdoc-error) :after (lambda (&rest _) (setq neft--checkdoc-found t))) (checkdoc-file "neft.el") (when neft--checkdoc-found (kill-emacs 1)))'
	@set +e; \
	out=$$($(EMACS) -Q --batch -L . --eval '(progn (require (quote package)) (add-to-list (quote package-archives) (quote ("melpa" . "https://melpa.org/packages/")) t) (package-initialize) (unless (package-installed-p (quote package-lint)) (package-refresh-contents) (package-install (quote package-lint))) (require (quote package-lint)))' -f package-lint-batch-and-exit neft.el 2>&1); \
	status=$$?; \
	set -e; \
	printf '%s\n' "$$out"; \
	rest=$$(printf '%s\n' "$$out" | grep -E ': (error|warning): ' | grep -vF '$(PACKAGE_LINT_ALLOW)' || true); \
	if [ -n "$$rest" ]; then \
	  echo 'package-lint reported findings (see above)' >&2; exit 1; \
	fi; \
	if [ $$status -gt 1 ]; then \
	  echo "package-lint failed to run (exit $$status)" >&2; exit 1; \
	fi

WINDOWS_ARCH ?= $(shell $(GO) env GOHOSTARCH)

build-windows:
	CGO_ENABLED=0 GOOS=windows GOARCH=$(WINDOWS_ARCH) $(GO) build -buildvcs=false -ldflags "-X github.com/nekomimist/neft/internal/version.Version=$(VERSION)" -o bin/neft.exe ./cmd/neft

build:
	$(GO) build -buildvcs=false -ldflags "-X github.com/nekomimist/neft/internal/version.Version=$(VERSION)" -o bin/neft ./cmd/neft

clean:
	rm -rf bin
