---
name: GPU memory for AI (gladsheim-gpu-memory)
source: build-step
step: 67-gpu-memory.sh
edition: mini
hardware: [all]
---
Lets an integrated AMD GPU (TUXEDO: Radeon 880M) use more system RAM for local
AI models (llama.cpp on Vulkan): leave the system max(16 GiB, 20 % of RAM), give
the GPU the rest, never below the kernel default (half). Same rule and commands
as Starhaven's starhaven-gpu-memory: `status`, `auto`, `set <GiB>` (at least
8 GiB stay for the system), `reset`, `detect`.

- **Command in every edition; automatic first-boot default only in standard
  and dx** (`gladsheim-gpu-memory.service`, once per machine, marker
  `/var/lib/gladsheim/gpu-memory-auto.done`). In mini: run
  `gladsheim-gpu-memory auto` once and reboot.
- Applied as a **local kernel argument** `ttm.pages_limit=…` (rpm-ostree kargs,
  survives image updates) when ttm is in the initramfs – Gladsheim's initramfs
  carries the GPU driver for the Plymouth splash, so /etc/modprobe.d would come
  too late. The build checks with `lsinitrd` and records the method in
  `/usr/share/gladsheim/gpu-memory-method`; without ttm in the initramfs it
  uses /etc/modprobe.d instead.
- Only on machines whose only GPU is an integrated AMD one (detected from PCI:
  the GPU shares its slot with the processor's own devices, vendor 1022).
