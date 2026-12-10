# Queued for the next build

Small changes Markus wants, but not worth a build of their own. Do them
together with the next build that is started for a better reason, then
delete the item here.

- **Firefox in the theme colours** (Markus, 2026-12-10). Firefox ignores the KDE
  colours (own grey theme, only dark/light). Plan: `gladsheim-theme` (KDE shell)
  writes `chrome/userChrome.css` into each Firefox profile with the palette's
  colours – toolbar, tabs, address bar, menus, accent – for dark and light;
  the image enables `toolkit.legacyUserProfileCustomizations.stylesheets`
  through Firefox's `policies.json` (Preferences). Colours only (CSS
  variables), no layout changes; the Firefox logo stays unchanged.
- **No Fedora start page** in Firefox: home page and new tab = Firefox's own
  new-tab page (policies.json), fits "based on Fedora" branding.
- **Optional: VS Code colour themes** generated per palette (themes repo →
  a local `.vsix`), installed and switched by `gladsheim-theme` when VS Code is
  installed through `gladsheim-app`.

Not planned (decided 2026-12-10): TUXEDO Control Center and Claude Desktop
(own designs, only dark/light), Electron Flatpaks such as Obsidian.
GTK/Qt Flatpaks and Distrobox apps already follow the colours.
