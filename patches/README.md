# Patch policy

`../scripts/prepare.py` is the executable source patch. It replaces exactly one upstream publish-config assignment with null, and checks the known application ID and build flags. The external updater is the only intended update mechanism. No Spectre check is bypassed. The build stops when the expected anchors change.

T3 Code is not enabled. A migration requires a new reviewed source adapter, telemetry policy, identity/data migration tests and explicit user approval. Do not simply change the repository name and publish under the same update feed.
