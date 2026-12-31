# Provider releases

The shared selector requires one combined archive named `urnetwork-provider-<version>.tar.gz` on the newest provider release. CI pins its tag through `PROVIDER_TAG`. The build checks both Linux paths before extracting. Runtime stages the native binary under /app and renames it into place before updating its version.

Run `sh tests/provider-release.sh` with jq and GNU tar. Errors for invalid fixtures are expected.

CI authenticates release API requests with `GIT_PAT` when configured, falling back to the built-in `GITHUB_TOKEN`. CI uses checkout's persisted credentials for the version commit. No token is passed to the Docker build or archive downloads. Runtime discovery remains unauthenticated.

Release API requests have three attempts per page. HTTP 403/429 waits honor numeric `Retry-After` and primary-rate-limit reset headers, or use exponential waits starting at 60 seconds with jitter. A required wait above 300 seconds (or an unknown primary reset) fails the lookup rather than retrying too early. Transient transport/HTTP 408/5xx failures also receive bounded retries. The offline suite covers authenticated and unauthenticated lookups, rate limits, retry exhaustion and invalid archives.

The pull-request dry run uses read-only checkout credentials and runs the offline tests. For same-repository PRs, it verifies both tokens against the live release API and validates and extracts both Linux binaries. It does not build or publish images, execute provider binaries, update version metadata, or push commits. Fork PRs run only the offline job.
