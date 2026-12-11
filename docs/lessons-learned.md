# Lessons learned – from the Valhalla builds

Everything the four earlier image repos found out the hard way, so Gladsheim
doesn't have to find it again. Collected 2026-12-08 from the commit history and
notes of:

| Repo | Desktop | Commits |
|---|---|---|
| Markus-Peter/Valhalla-COSMIC | COSMIC, TUXEDO | 28 |
| Markus-Peter/Valhalla-Minimal | COSMIC, guest/browsing | 13 |
| Markus-Peter/Valhalla-COSMIC-ASUS-ROG | COSMIC, ROG + NVIDIA | 6 |
| Markus-Peter/Valhalla-Hyprland-Tuxedo | Hyprland + Omarchy, TUXEDO | 47 |

Status markers: **[in Gladsheim]** already applied here · **[later]** applies
when that part is added · **[open]** found but never fixed.
Desktop-only lessons (COSMIC themes, Omarchy scripts) are at the end, shortened.

Not taken over on purpose: the icon sets, cursors and wallpapers – Gladsheim
starts its look from scratch. Only the colours of the palettes are kept (Claude
project doc `claude/palettes-from-valhalla.md`).

---

## 1. Build pipeline

- **Rechunk after building** (`rpm-ostree compose build-chunked-oci --bootc
  --format-version=2`, run from the built image itself, with root Podman). Updates
  then download only changed layers. Files no package owns (compiled kernel
  modules, `/usr/lib/opt/*`) get their own layer through a `user.component`
  xattr (`build_files/component.sh`). **[in Gladsheim]**
- **Never publish unsigned.** The image installs a policy that trusts only signed
  versions of itself; one unsigned push made installed Minimal systems reject
  every later update. The CI now refuses to build without the signing secret and
  checks it matches `cosign.pub`. **[in Gladsheim]**
- **Signing policy details:** registry paths are lowercase (`${IMAGE_VENDOR,,}`);
  create `/etc/containers/policy.json` from `/usr/share/containers/policy.json`
  before adding the rule. **[in Gladsheim]**
- **A push cancels a running build** (concurrency group). Batch related fixes
  into one push; staged-only commits use `[skip ci]`. Never push while a build is
  running (Markus's rule).
- Builds take ~16 min (Hyprland with stage 2 longer). Ask Markus before starting
  one; diagnose with quick checks first. Cancel only after more than 5 failed
  attempts, then decide together.
- **Fedora's container image (`registry.fedoraproject.org/fedora`) has no
  Python** – install `python3` in a build stage before using it (first Gladsheim
  build, 2026-12-08). **[in Gladsheim]**
- **Set the signing secret straight from the file**, not by copy-paste:
  `gh secret set SIGNING_SECRET -R <owner>/<repo> < cosign.key`. A pasted key
  failed with "invalid pem block" (2026-12-08). The CI says so clearly now.
  **[in Gladsheim]**
- **Resolve package sets in a Fedora container first** (`podman run
  fedora:45 dnf5 install --assumeno …`) – catches renamed packages in seconds
  instead of a failed 16-minute build.
- **Pin downloads with a checksum** (`versions.env`: version + sha256, bump
  both together). No `releases/latest`, no branch names. Exception: Claude
  Desktop (new release every few days) – latest, and a failure only warns.
  Markus wants few outside dependencies. **[in Gladsheim]** for Claude Desktop
- **Fail loudly, never ship silently broken.** Valhalla Minimal shipped without
  any of its themes because the theme step only warned. Anything the image is
  supposed to contain is checked at the end of its step and fails the build.

## 2. Packages and dnf

- **Never `--allowerasing` on swaps.** A mesa freeworld swap with it erased
  ~130 packages (the whole COSMIC desktop, the greeter, Firefox). Swap without
  it so a conflict fails the build. **[in Gladsheim]** (05-codecs.sh; the
  ffmpeg swap needs --allowerasing, so a guard fails the build if anything but
  `*-free` packages disappears)
- **Desktop guard:** `check-desktop.sh` after every risky step fails the build if
  a core desktop package disappeared. **[in Gladsheim]** (KDE list)
- Since Fedora 44 VA-API lives in `mesa-dri-drivers`; RPM Fusion's
  `mesa-va-drivers-freeworld` conflicts – make it best-effort. **[in Gladsheim]**
- `tuned-ppd` is in the base and serves the power-profiles D-Bus API;
  `power-profiles-daemon` conflicts with it. Keep `tuned-ppd`.
- **ROCm:** Fedora 45's `llama-cpp` pulls in 20 ROCm packages (4.8 GiB). Use
  upstream's Vulkan build (pinned + sha256) and fail the build if any ROCm
  package gets in. **[later]**
- `install_weak_deps=False` everywhere – but then explicitly install what a
  feature only *recommends* (see ISO: libblockdev plugins; neovim pulled Node.js
  via tree-sitter-cli with weak deps on). **[in Gladsheim]**
- **Third-party repos lag behind new Fedora releases** (TUXEDO, Docker): use the
  newest release ≤ ours that exists. **[in Gladsheim]** (TUXEDO)
- Docker CE creates its group in `%pre`, which never reaches `/etc/group` on an
  image system → `docker.socket` failed at boot. Ship a `sysusers.d` entry.
  **[later]**
- VS Code as RPM (Microsoft repo), not Flatpak: the Flatpak's terminal and
  extensions can't see host tools. Its desktop file is
  `com.microsoft.VSCode.desktop` now, not `code.desktop`. **[later]**
- Steam as native RPM (RPM Fusion nonfree) with 32-bit Mesa, GameMode,
  MangoHud – on all builds (decision 2026-12-07). **[later]**
- Dropped on purpose: ydotool (root service that can type into any window),
  Handy.

## 3. Kernel modules

- **TUXEDO drivers:** the RPM ships only DKMS source. Compile at image build
  time for the image's kernel (not `uname -r`), install `tuxedo-drivers` with
  `tsflags=noscripts`, check `tuxedo_keyboard` and `tuxedo_io` exist, remove the
  headers with `rpm -e --nodeps` (a plain `dnf remove` also removes the drivers),
  disable `dkms.service`, delete `/var/lib/dkms`. **[in Gladsheim]**
- **Never let the build pull a newer kernel.** dkms recommends
  `kernel-devel-matched`, which upgraded the image kernel and broke the build.
  Exclude `kernel*`, no weak deps, and install `kernel-devel(-matched)` for
  exactly the image kernel – from Koji once the repos have moved on.
  **[in Gladsheim]**
- **NVIDIA (ROG):** never install `akmod-nvidia` (its scriptlet builds as root,
  akmods refuses, dnf5 aborts). Extract the kmod source RPM and `rpmbuild` it for
  the image kernel; install it together with the driver so it satisfies
  `nvidia-kmod`. 32-bit NVIDIA libraries in the same transaction, fail if their
  version differs. Needs `rpm-build`. Secure Boot: MOK certificate for module
  signing. nouveau kept out of the initramfs. `prime-run` for the dGPU.
  **[later]** (ROG spin)

## 4. System integration

- **`/opt` is `/var/opt` on atomic systems** and `/var` isn't updated by image
  updates. Move RPM content to `/usr/lib/opt` and link it back with tmpfiles.
  **[in Gladsheim]**
- **SELinux:** files in `/usr/lib/opt` get `lib_t`, and systemd refuses to start
  services from them (`tccd`: `denied { entrypoint }`). `semanage fcontext -a -e
  /opt /usr/lib/opt`, and fail the build if `tccd` would still be `lib_t`.
  **[in Gladsheim]**
- TCC needs `xrandr`. **[in Gladsheim]** (app note, TUXEDO spins)
- **Display manager:** Fedora enables it at install time, not in the image.
  Systems arriving via `bootc switch` from another image booted to a text
  console. Enable it in the image and fail if `display-manager.service` isn't the
  right one. **[in Gladsheim]** – KDE on Fedora 44+ uses **Plasma Login
  Manager** (`plasma-login-manager`, `plasmalogin.service`), not SDDM; Kinoite 45
  has no SDDM at all (second Gladsheim build, 2026-12-08). Custom SDDM login
  themes no longer apply. **Gladsheim switched back to SDDM** with
  sddm-astronaut-theme (55-login.sh), on Wayland with KWin as the greeter's
  compositor, by Markus's choice for the look. **If login problems appear,
  suspect SDDM first** (rollback path: enable plasmalogin.service again).
- **Flatpaks:** Fedora's remote builds without H.264/H.265 (VLC: "Codec not
  supported"). Flathub unfiltered as system remote, reinstall Fedora-remote apps
  from Flathub, switch Fedora's remotes off, mask `flatpak-add-fedora-repos`.
  **[in Gladsheim]**
- **Automatic updates:** `AutomaticUpdatePolicy=stage` +
  `rpm-ostreed-automatic.timer` – download in the background, applied at the next
  reboot you choose. **[in Gladsheim]**
- **Users that arrive via `bootc switch` never get `/etc/skel`.** Seed user
  config at login, never overwriting. **[later]** (KDE shell defaults)
- **German keyboard:** `/etc/vconsole.conf` (`KEYMAP=de`, `XKBLAYOUT=de`) for
  console and disk prompt, X11 `00-keyboard.conf` for the login screen,
  `LANG=en_US.UTF-8`. Machines with their own setting keep it. **[in Gladsheim]**
- Nautilus previews need thumbnailers: `glycin-thumbnailer` (images), `papers`
  (PDF), video; the build checked one exists for PNG, PDF, MP4. **[in Gladsheim]**
  (15-files.sh: glycin-thumbnailer, papers-thumbnailer, ffmpegthumbnailer;
  Dolphin's KIO thumbnailers don't work for Nautilus)
- **Nautilus on Plasma** (Gladsheim, 2026-12-10): Dolphin removed (guarded –
  only `dolphin*` may disappear), Nautilus default for `inode/directory` in
  `/etc/xdg/kde-mimeapps.list` + `mimeapps.list`; it provides
  `org.freedesktop.FileManager1`, so "show in folder" from other apps lands
  there. KDE's file dialogs are KIO's own, not Dolphin – unaffected. Mounts made
  in Nautilus (gvfs) aren't visible in KDE dialogs (KIO) and vice versa; the
  trash is shared. One indexer only: LocalSearch on (started with
  `plasma-workspace.target`), Baloo off via `/etc/xdg/baloofilerc` – Baloo
  can't be removed, Plasma links against it. **[to verify in the VM]**
- Firewall: firewalld (not ufw); port 22 closed by default. **[later]**

## 5. Branding and trademarks

- Fedora's trademark guidelines: a derived system uses `generic-logos` instead
  of `fedora-logos` and may say "based on Fedora", not present itself as Fedora.
  `dnf swap fedora-logos generic-logos`, then run the desktop guard.
  **[in Gladsheim]**
- `os-release`: change `PRETTY_NAME`, `VERSION`, `VARIANT`, URLs; **keep
  `NAME` and `ID=fedora`** (dnf, bootc and repos rely on them). The build fails if
  the base's name is still there. **[in Gladsheim]** (`LOGO=gladsheim-logo`,
  the Yggdrasil logo from the themes repo, `branding/`)
- Credit upstream projects and ship their licences (`/usr/share/licenses`,
  a CREDITS file), say the project isn't endorsed by them. **[later]**

## 5b. The Gladsheim look (new, 2026-12-08)

- Three repos: `themes` (colours as data + generated files per desktop),
  `Gladsheim-KDE-shell` (how KDE applies them, layouts, switches), `Gladsheim`
  (pins both by commit in `versions.env`, installs them in `40-look.sh`).
- New users get the default colours before any script runs: the default
  scheme's colours are written into `/etc/xdg/kdeglobals`; window buttons and
  4 workspaces via `/etc/xdg/kwinrc`; Konsole profile via `/etc/xdg/konsolerc`.
- Panels can only be laid out inside a running Plasma session
  (`PlasmaShell.evaluateScript`), so `gladsheim-first-look` (autostart, once
  per user) applies the layout – also for users arriving via `bootc switch`.
- GTK colours go into a marked block at the end of `~/.config/gtk-*/gtk.css`
  (CSS `@import` lines must stay on top; later definitions win over KDE's own
  imported `colors.css`). **[to verify in the VM]**

## 6. Boot look (GRUB and splash)

- `/boot` isn't part of the image: a boot-time service (`valhalla-grub-sync`)
  writes the GRUB theme + `custom.cfg`, remounting `/boot` rw only when
  something changed, leaving a foreign `custom.cfg` alone. **[in Gladsheim]**
  (`gladsheim-grub-sync`; also takes over a Valhalla system's `custom.cfg` and
  removes `/boot/grub2/valhalla`)
- **Fedora's signed GRUB can't read PNG**, and one unreadable image makes GRUB
  drop the whole theme. Use baseline JPEGs; the build fails on PNG or
  progressive JPEG. **[in Gladsheim]**
- **With Secure Boot on, signed GRUB refuses unsigned font files.** Load fonts →
  normal theme; refused → a fallback theme laid out for GRUB's built-in 8×16 font
  at 800×600 (ASCII key hints). Tested with shim 16.1-7, grubx64.efi 2.12-83, OVMF
  Secure Boot on and off. **[in Gladsheim]**
- GRUB menu timeout: 7 s in Valhalla; **5 s in Gladsheim** (Markus,
  2026-12-08). Logo: the Yggdrasil ring – Markus keeps it as the boot logo
  (themes repo `branding/gladsheim-logo-yggdrasil.svg`). **[in Gladsheim]**
- Plymouth splash with own logo: rebuild the initramfs with the base image's own
  dracut arguments. **[in Gladsheim]**

## 7. Live ISO and installer

- **Titanoboa needs a live variant** ("container-native ISO contract"): live-boot
  packages, a live initramfs, `/usr/lib/bootc-image-builder/iso.yaml`, Anaconda.
  Built in `Containerfile.live` `FROM` the published image, only inside the ISO
  workflow, never pushed – the image the laptop runs stays untouched. **[later]**
- **UEFI files:** bootc images never write `/boot`, and Fedora keeps the EFI
  binaries under `/usr` (path varies per release). Unpack `shim-x64`,
  `grub2-efi-x64`, `grub2-efi-x64-cdboot` fully, find `shimx64/grubx64/mmx64/
  gcdx64.efi` by name, lay out `EFI/BOOT` + `EFI/fedora` in `/boot/efi/EFI`.
  **[later]**
- **Anaconda showed no disks:** blivet only recommends its libblockdev plugins;
  with weak deps off install them explicitly. **[later]**
- The installer installs the **container image from ghcr.io** (needs internet),
  not a copy of the live system – Gladsheim's ISO installs the **`:stable`**
  channel (release channels, 2026-12-11), never `:dev`/`:latest`. Afterwards
  turn on signature checks:
  `sudo bootc switch --enforce-container-sigpolicy ghcr.io/markus-peter/<image>:stable`.
- The live session must not update itself in the background.
- ISO testing in a VM needs **UEFI firmware** (OVMF).
- Pull the image into root's Podman storage before Titanoboa runs.
- ISO as a 35-day Actions artifact, built monthly + on demand. **[later]**
- **[open] Install aborted near the end (ROG ISO in a VM, 2026-12-07):** the live
  ISO's `/mnt` is a symlink, which breaks `systemd-tmpfiles` (exit code 73).
  Planned fix: a real `/mnt` directory in `iso_files/build-live.sh` – needed in
  every ISO (COSMIC, Minimal, ROG). Never applied in any repo. Full notes in the
  Claude project doc `iso-build-notes.md` (Hyprland project).
- **[open] Installer password:** minimum new-user password length 3 – this is an
  installer (Anaconda) setting, not an image setting.
- **[open] ISO branding:** no Fedora logo/wordmark in installer, boot menu and
  splash; Fedora attribution per the trademark guidelines.
- **First user on first boot (Markus, 2026-12-10 – keep for the ISO):** the
  installed system needs a way to create the first user at first boot.
  Fedora 45 KDE ships **plasma-setup**, KDE's own first-run assistant for a
  machine without a user (it runs through SDDM autologin as user
  `plasma-setup`). Look at it for the Gladsheim ISO, as an alternative to
  Anaconda's user page – Gladsheim currently switches its autologin off
  (docs/next-build.md), so the ISO build must turn it back on only for the
  first boot. **[later]** (ISO)
- For a live session that should open the installer: autologin into the live
  user + an "Install" menu entry that is gone after installing (Hyprland plan).
- ROG ISO: extra boot entries to test sleep variants.

## 8. Shell-script gotchas

- `set -o pipefail` + `cmd | grep -q` / `| head` → SIGPIPE, exit 141. Write to a
  file, then grep.
- `test a && test b` doesn't stop `set -e` when `a` fails – one test per line.
- `find dir -name 'x-*'` also matches `dir` itself – use exact paths.
- `cp -n` fails on newer coreutils – use `cp --update=none`.
- `((n++))` returns failure when `n` was 0 – use `n=$((n + 1))`.
- SDDM's greeter logs to journald unless stderr is a terminal – run load tests
  in a pty.
- sddm-astronaut: the user icon inside the name field is tinted to one colour
  and tiny – a logo there is invisible. The theme's `PartialBlur` blurs the
  middle of the backdrop, so anything drawn there (a watermark) disappears.
  Gladsheim puts the logo as its own Image above the name field (patched
  LoginForm.qml, checked in 55-login.sh) and turns the blur off (VM test,
  2026-12-08).
- An SVG drawn with `currentColor` renders black in Qt's Image – write a
  copy with a real colour.
- Kröhnkite (KWin tiling script) ships as TypeScript; the global `tsc` of the
  day may not compile it (TypeScript 7 dropped `outFile`). Build it with the
  exact TypeScript from its package-lock.json (`npm ci`) in a separate
  Containerfile stage, so Node never lands in the image (2026-12-08).
- Plasma desktop widgets: a command started from a widget runs inside
  plasmashell's service, so a `systemctl --user restart plasma-plasmashell`
  in that command ends the command too – start such commands with
  `systemd-run --user` (Gladsheim Center layout switch, VM 2026-12-08).
- The lock screen is Plasma's (kscreenlocker), not SDDM: its backdrop is set
  in `/etc/xdg/kscreenlockerrc`, the user picture is `~/.face.icon` (or
  AccountsService).
- Hyprland refuses to start as root – run its checks as an unprivileged user.

## 9. Desktop-specific (for reference)

**COSMIC:** themes generated with COSMIC's own theme code (themegen) at the
libcosmic revision of the release; Constellations = theme bundles; GNOME apps
follow COSMIC colours by default; Qt apps via qt6ct; animated Bibata cursors are
symlinked folders – follow them or the busy frames are missing; keep
`tuned-ppd` (cosmic-settings needs it).

**Omarchy/Hyprland:** Arch vs Fedora names are *the* typical bug (desktop files,
commands, `uwsm-app` missing from the COPR uwsm); Quickshell and the titlebar
plugin must be built against the image's exact Qt/Hyprland; patches to upstream
files must match exactly once or the build fails; a live health check
(`valhalla-doctor`, also run as build audit) paid off; Omarchy's first-run
failed on Arch-only units (OWE) and repeated its welcome at every login; without
the screensaver binary the desktop froze at idle.

**Ideas worth carrying over to Gladsheim:** a `gladsheim-doctor` (live check +
build audit), a `CLAUDE.md` for Claude Code running inside the system, a
`docs/test.md` per release candidate.

## Licences – what a public image may contain (decisions 2026-12-09)

Shared with Starhaven (project "Linux immutable", doc
`claude/icon-licences-and-rules.md`). Not legal advice; check with a lawyer
before publishing.

- **Nothing whose licence forbids redistribution goes into the image.**
  Claude Desktop (Anthropic, proprietary – also as the community repackaging)
  and Microsoft's VS Code are **menu installs**: the image only ships a
  "click to install" entry, `gladsheim-app` downloads the app from its
  publisher into the user's home on request and updates it daily. App notes:
  `source: menu`. 60-system.sh fails the build if such a package is in the
  image. Same for Google Chrome and similar, should they ever come up.
- **Codecs:** full ffmpeg/GStreamer (H.264/H.265 are patent-encumbered) stay in
  the image – common practice in uBlue images, accepted. **libdvdcss stays
  out** (circumvents DVD copy protection, RPM Fusion's "tainted" repo).
- **Icons:** never recolour or reshape a brand's logo (Firefox, Steam, VS Code,
  Signal …) – original icon or none. Own drawings only for generic functions.
  Track source and licence per icon.
- The dock/menu entry name stays the same before and after a menu install
  (`gladsheim-<app>.desktop`; the user's copy overrides the image's), so a
  pinned dock icon installs first and launches afterwards.
- **Firefox ignores KDE's colours** (own theme, only dark/light). The palette
  goes into `chrome/userChrome.css` + `userContent.css` per profile (marked
  block, written by gladsheim-theme; a user path unit catches new profiles);
  Firefox reads them only with `toolkit.legacyUserProfileCustomizations.stylesheets`,
  set as a default in `/etc/firefox/policies/policies.json`. Colours via CSS
  variables only – no layout changes, logo untouched. Same file sets Firefox
  Home instead of Fedora's start page (2026-12-10). **[to verify in the VM]**
- **Clipboard and X11 apps on KDE:** KWin passes the clipboard to XWayland
  apps only while one of them has focus (intentional, KDE bug 470175 / 489103);
  GNOME passes it always. So background clipboard monitors in X11 apps
  (JDownloader) work on GNOME but not on KDE. Gladsheim's fix:
  `gladsheim-clip-to-jdownloader` (KDE shell) listens to Klipper over D-Bus and
  sends copied links to JDownloader's Click'n'Load port 9666 (2026-12-11).
  **[to verify in the VM]**
- **Boot test in CI** (`.github/workflows/boot-test.yml`, by hand): Gladsheim
  has no SSH server running, so bcvk's `run-ssh` times out although the VM
  boots. Instead a throw-away copy of the image gets a report service (timer,
  3 min after boot) that writes into the journal and powers off;
  `bcvk ephemeral run --log-dir=journal,…` brings the journal out. Use the
  ubuntu-26.04 runner (the bootc setup action installs 26.04 packages; on
  24.04 base-files failed). First result (2026-12-11): graphical.target after
  ~43 s in the slow CI VM; `bootloader-update.service` fails there only (no
  real disk); tuned + tuned-ppd ~22 s on the critical chain in VMs; ldconfig
  5 s on the first boot after an update.
- The F45 wallpaper has `images` and `images_dark`: Plasma shows the dark
  picture with a dark colour scheme and the light one with a light scheme – the
  desktop background changes with the theme's dark/light mode.

## Release channels and versions (2026-12-11, same as Starhaven)

- CI pushes each green build only to **`dev`**, plus permanent tags: the
  version `45.YYYYMMDD` (`.1`, `.2` … for more builds that day) and the commit
  SHA. `testing`, `stable` (and `latest`, which follows stable from the first
  promotion on) are set only by **`promote.yml`**: retagging by digest with
  `skopeo copy`, `cosign verify` afterwards – nothing is rebuilt or re-signed.
  `stable` only from a digest that was `testing` (permanent tag
  `tested-<12 hex>`).
- Machines follow the tag they booted from (bootc + staged automatic updates);
  `gladsheim-channel dev|testing|stable` switches (staged, next reboot).
- os-release: `VERSION="45.YYYYMMDD alpha"`, `IMAGE_VERSION`, PRETTY_NAME with
  the date version; **`ID=fedora` and `VERSION_ID=45` stay** (dnf, repos).
  Milestone word in VERSION until 1.0 (now alpha). OCI label
  `org.opencontainers.image.version`.
- Later: a clean-up rule for old builds that only ever were `dev`.

## GPU memory for local AI (2026-12-11)

- `ttm.pages_limit` (4 KiB pages) raises how much RAM an integrated AMD GPU may
  borrow; kernel default is half the RAM. Gladsheim's initramfs carries the GPU
  driver (Plymouth), so ttm reads its options before the real /etc exists – the
  value is a **local kernel argument** (rpm-ostree kargs), not /etc/modprobe.d
  as in Starhaven (which keeps ttm out of its initramfs). The build decides
  with `lsinitrd` and records it. Details: apps/GPU Memory for AI.md.

