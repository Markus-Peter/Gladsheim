---
name: Multimedia Codecs
source: build-step
step: 05-codecs.sh
edition: mini
hardware: [all]
---
Full codecs from RPM Fusion (free, nonfree, tainted): ffmpeg instead of
ffmpeg-free, GStreamer bad-freeworld / ugly / libav, libdvdcss, video
thumbnails in Dolphin (ffmpegthumbs). Hardware H.264/H.265 decoding via
mesa-va-drivers-freeworld only if it installs cleanly (best effort – since
Fedora 44 it conflicts with mesa-dri-drivers). Recipe from Valhalla-COSMIC.
