---
name: Claude Desktop
source: github-rpm
id: aaddrick/claude-desktop-debian
match: claude-desktop[^/]*x86_64\.rpm$
edition: mini
hardware: [all]
---
The Claude desktop app, as an RPM repackaged by the community project
claude-desktop-debian (same source as in Valhalla). Always the newest release
at build time – not pinned, it updates every few days. A failed download only
warns, it does not fail the build.
