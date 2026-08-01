// Package version holds the neft executable's build-time version string.
package version

// Version is the neft executable's build version, overridden at link time
// with -ldflags "-X github.com/nekomimist/neft/internal/version.Version=vX.Y.Z".
var Version = "dev"
