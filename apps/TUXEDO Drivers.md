---
name: TUXEDO Drivers
source: build-step
step: 20-hw-tuxedo.sh
edition: mini
hardware: [tuxedo]
---
Kernel modules (keyboard, fans, sensors). The RPM only ships source, so the
build step compiles them for the image's own kernel. Taken over from
Valhalla-COSMIC, where it works on the InfinityBook.
