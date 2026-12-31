# Release process

Main pushes and manual runs rebuild unconditionally. Scheduled runs compare the upstream version with version.txt. Only record a release after both registry pushes succeed.

Release checks prefer GIT_PAT, falling back to the built-in Actions token; version commits use checkout credentials. A failed release lookup must stop publication without modifying version metadata.

Pull requests run a non-publishing dry run; same-repository PRs also validate live release access and archive contents.
