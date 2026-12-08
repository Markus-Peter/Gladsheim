---
name: Claude Code (CLI)
source: first-login
id: claude-code
edition: mini
hardware: [all]
---
Installed into each user's home at the first login with Anthropic's official
installer (`claude.ai/install.sh`), so it updates itself. Done by
`gladsheim-user-setup` (systemd user service); it retries at the next login if
there was no network.

Before images go public: make this opt-in instead of automatic.
