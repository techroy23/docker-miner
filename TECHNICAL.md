# Provider releases

The shared selector requires one combined archive named `urnetwork-provider-<version>.tar.gz` on the newest provider release. CI pins its tag through `PROVIDER_TAG`. The build checks both Linux paths before extracting. Runtime stages the native binary under /app and renames it into place before updating its version.

Run `sh tests/provider-release.sh` with jq and GNU tar. Errors for invalid fixtures are expected.
