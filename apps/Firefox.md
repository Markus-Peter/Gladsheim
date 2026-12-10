---
name: Firefox
source: build-step
step: 40-look.sh
edition: mini
hardware: [all]
---
Fedora's Firefox from the Kinoite base. Firefox ignores KDE's colours, so
gladsheim-theme writes the palette into each profile's userChrome.css and
userContent.css (toolbar, tabs, address bar, menus, accent, new-tab page);
`/etc/firefox/policies/policies.json` allows those files and sets Firefox Home
as start page instead of Fedora's. Defaults only – users can change them.
The Firefox logo stays untouched (brand rules).
