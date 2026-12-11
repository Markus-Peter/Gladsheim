# Gladsheim – notes for Claude

Gladsheim is Markus's image-based (bootc) Fedora Atomic system with KDE Plasma
(Kinoite base), built in GitHub Actions and published on ghcr.io. Successor of
the Valhalla builds (COSMIC, Minimal, ROG, Hyprland). Owner: Markus (Austria,
German keyboard; English system language).

**Read `docs/lessons-learned.md` before changing the build.** It holds what the
four Valhalla repos found out (TUXEDO drivers, SELinux, signing, ISO, GRUB, …).
When you solve something new, add it there. **Check `docs/next-build.md`** (if it exists):
small changes queued to ride along with the next build.

## Working rules (Markus)

- Explain a change before pushing; push only after his OK.
- Never push while a build is running (a push cancels it).
- Ask before starting a long-running action (a build is ~15 min); diagnose with
  quick checks first.
- A failing build: fix and push without asking again, up to 5 failed
  attempts; after the 5th, stop and decide together (Markus, 2026-12-08).
- Few outside dependencies, pinned with checksums (exception: Claude Desktop).
- The look starts from scratch: don't bring back the Valhalla icon sets.
- Release channels: CI only ever pushes `dev`; `testing`/`stable`/`latest`
  only through promote.yml. The ISO installs `:stable`. Keep `ID=fedora` and
  `VERSION_ID=45` in os-release.
- Licences: nothing that may not be redistributed goes into the image
  (Claude Desktop, VS Code → `source: menu`, installed by `gladsheim-app`);
  no libdvdcss; never recolour brand logos. See lessons-learned "Licences".

## How the repo works

| Path | What |
|---|---|
| `spins/*.md` | one note per image: base, Fedora release, edition, hardware |
| `apps/*.md` | one note per app: source (rpm, github-rpm, flatpak, first-login, menu, build-step), edition, hardware |
| `Software.base` | Obsidian table view over `apps/` |
| `build_files/apps.py` | the only reader of the notes: `check`, `matrix`, `table`, `lists` |
| `Containerfile` | stage `lists` runs apps.py for the spin; the image stage runs `build_files/build.sh` |
| `build_files/steps/*.sh` | in order; each step reads `/lists/spin.env` and skips what isn't for its spin |
| `build_files/versions.env` | pinned commits of the themes and KDE-shell repos – bump to take over their changes |
| `system_files/` | copied 1:1 into the image |
| `.github/workflows/build.yml` | plan (checks notes, builds the matrix) → one build job per spin → rechunk → push `dev` + version + SHA tags → sign |
| `.github/workflows/promote.yml` | by hand: retag a build's digest to `testing` / `stable` (+ `latest`) |
| `.github/workflows/boot-test.yml` | by hand: boot a published tag in a VM, report boot time, failed units, errors |

Editions: `mini` ⊂ `standard` ⊂ `dx` – an app note's `edition` is the lowest
edition that includes it. Hardware: `amd`, `nvidia`, `rog`, `tuxedo`, or `all`.

Add an app: new note in `apps/`, run `python3 build_files/apps.py check`.
Add a spin: new note in `spins/` (file name = image name).

Related repos: `Markus-Peter/Gladsheim-KDE-shell` (widgets, layout switches),
`Markus-Peter/themes` (palettes, icons, wallpapers) – both pinned by the image
once they exist.
