# Update troubleshooting

Check the upstream tag and archive members against TECHNICAL.md. Keep both authentication modes on the shared updater.

For HTTP 403/429 during release discovery, inspect the rate-limit diagnostics before changing the archive selector. CI prefers GIT_PAT and falls back to the built-in Actions token; GH_PAT is not the configured secret name.
