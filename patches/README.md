# Patch policy

`../scripts/prepare.py` applies the local adaptations to each upstream checkout. It disables upstream publishing, checks the known application ID and build flags, then applies `strata-bridge.patch` with `git apply --check` first. If upstream changes overlap the patch, the build stops for review. The patch was authored against M3 commit `b04a1049af3a1d33ac37f7da6d01d90894575278`.

The Windows build adds the Cloudflare Access proxy and progress bridge to M3. It does not contain Cloudflare credentials. At sidecar startup, the M3 server reads the Cloudflare values from the uniquely matching Strata provider environment and the local proxy token from the enabled `strata-friend` inference server's protected API-key setting. The API key is shared with the sidecar only when that server points to a loopback `/v1` URL. The external updater remains the only intended update mechanism. No Spectre check is bypassed.

T3 Code is not enabled. A migration requires a new reviewed source adapter, telemetry policy, identity/data migration tests and explicit user approval. Do not simply change the repository name and publish under the same update feed.
