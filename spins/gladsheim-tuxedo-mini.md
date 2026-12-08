---
image: gladsheim-tuxedo-mini
base: kinoite          # quay.io/fedora-ostree-desktops/<base>
fedora: 45             # current stable Fedora; 46 comes around April 2027 – change here
edition: mini          # mini → standard → dx (each includes the one before)
hardware: tuxedo       # amd | nvidia | rog | tuxedo
---
# Gladsheim TUXEDO mini

The first spin: Fedora Kinoite (KDE Plasma) with the TUXEDO drivers and the
TUXEDO Control Center, plus only the apps marked `edition: mini` in `apps/`.
Kept small so builds are fast while the base gets settled.

Target machine: TUXEDO InfinityBook Pro AMD Gen10.

Image: `ghcr.io/markus-peter/gladsheim-tuxedo-mini:latest`
