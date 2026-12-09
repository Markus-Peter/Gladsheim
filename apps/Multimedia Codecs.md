---
name: Multimedia Codecs
source: build-step
step: 05-codecs.sh
edition: mini
hardware: [all]
---
Full codecs from RPM Fusion (free, nonfree): ffmpeg instead of ffmpeg-free,
GStreamer bad-freeworld / ugly / libav, video thumbnails in Dolphin
(ffmpegthumbs). In the public image on purpose (decision 2026-12-09: H.264/H.265
are patent-encumbered, common practice in uBlue images). **No libdvdcss** and
no "tainted" repo: it circumvents DVD copy protection. Hardware H.264/H.265 decoding via
mesa-va-drivers-freeworld only if it installs cleanly (best effort – since
Fedora 44 it conflicts with mesa-dri-drivers). Recipe from Valhalla-COSMIC.
