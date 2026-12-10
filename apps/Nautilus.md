---
name: Nautilus (file manager)
source: build-step
step: 15-files.sh
edition: mini
hardware: [all]
---
The file manager (Markus, 2026-12-10) – **Dolphin is removed**. With Sushi
(Space = big preview), thumbnails for pictures (glycin, incl. WebP/AVIF/HEIC),
videos (ffmpegthumbnailer, full codecs) and PDFs (papers-thumbnailer), phones
(gvfs-mtp) and Windows shares (gvfs-smb). Default for folders; first in the
dock. Search: GNOME's LocalSearch (starts with Plasma); KDE's Baloo stays
installed but is switched off (`/etc/xdg/baloofilerc`), so only one indexer
runs. Colours: GTK 4 / libadwaita follows the theme through gladsheim-theme's
gtk-4.0 file and the portal's dark/light + accent.
