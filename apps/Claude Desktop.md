---
name: Claude Desktop
source: menu
id: claude-desktop
edition: mini
hardware: [all]
---
**Not in the image** (decision 2026-12-09): it is Anthropic's proprietary app,
and a public image must not redistribute it. The app menu (and the dock) shows
"Claude Desktop – click to install"; `gladsheim-app install claude-desktop`
then downloads the newest AppImage of the community repackaging
claude-desktop-debian (aaddrick) from GitHub into the user's home
(`~/.local/share/gladsheim/apps/claude-desktop`) and puts the real app in its
place in the menu, with the `claude://` sign-in handler. Updated daily by
`gladsheim-app-update.timer`. Same rule as in Starhaven.
