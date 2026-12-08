---
name: Kröhnkite (tiling)
source: build-step
step: 40-look.sh
edition: mini
hardware: [all]
---
Automatic tiling for KWin (KWin script, anametologin/krohnkite), built from
the commit pinned in `build_files/versions.env` in the Containerfile's
`krohnkite` stage (TypeScript from npm at the lockfile's checksum; Node stays
out of the image). Off by default; switched with the tiling toggle in the
Gladsheim Center card or `gladsheim-tiling on|off`. Global for all workspaces.
