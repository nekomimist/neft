.PHONY: test test-go test-el build clean

EMACS ?= emacs
GO ?= go
VERSION ?= $(shell git describe --tags --always --dirty 2>/dev/null || echo dev)

test: test-go test-el

test-go:
	$(GO) test ./...

test-el:
	$(EMACS) -Q --batch -L . -L test -l test/neft-test.el -f ert-run-tests-batch-and-exit

build:
	$(GO) build -buildvcs=false -ldflags "-X github.com/nekomimist/neft/internal/version.Version=$(VERSION)" -o bin/neft ./cmd/neft

clean:
	rm -rf bin
