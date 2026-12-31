# Update troubleshooting

Check the upstream tag and archive members against TECHNICAL.md. Keep both authentication modes on the shared updater.

For HTTP 403/429 during release discovery, inspect the rate-limit diagnostics before changing the archive selector. CI uses the built-in Actions token, not GH_PAT.
