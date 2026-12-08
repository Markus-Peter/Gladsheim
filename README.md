# Gladsheim

Image-based (bootc) **Fedora Atomic with KDE Plasma**, one repo for all spins.

| Spin | Image | Status |
|---|---|---|
| TUXEDO mini | `ghcr.io/markus-peter/gladsheim-tuxedo-mini` | first build |

Planned: editions `standard` and `dx`, hardware spins `amd`, `nvidia`, `rog`.

## What's in an image

Decided per app in `apps/` (one Markdown note per app) and per spin in
`spins/`. Open the repo folder as an **Obsidian** vault: `Software.base` shows
all apps as a table, with a view per spin. Every build also writes a
"Software per spin" table to its Actions job summary.

TUXEDO mini = Fedora Kinoite 45 + TUXEDO drivers (built into the image) +
TUXEDO Control Center + Claude Desktop + Git, GitHub CLI; Obsidian from Flathub
at first boot; Claude Code (CLI) in your home at first login.

## Switch an existing atomic system to Gladsheim

```bash
sudo bootc switch ghcr.io/markus-peter/gladsheim-tuxedo-mini:latest
systemctl reboot
```

Back to the previous system: choose it in the boot menu, or
`sudo bootc rollback && systemctl reboot`.

After the first boot, turn on signature checks:

```bash
sudo bootc switch --enforce-container-sigpolicy ghcr.io/markus-peter/gladsheim-tuxedo-mini:latest
```

## Repo

See `CLAUDE.md` for the layout and the working rules, and
`docs/lessons-learned.md` for what the earlier Valhalla builds taught.

Gladsheim is based on Fedora Linux and is not produced or endorsed by the
Fedora Project.
