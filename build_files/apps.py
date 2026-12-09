#!/usr/bin/env python3
"""Gladsheim software lists: apps/*.md (one note per app) + spins/*.md (one per image).

Both are Markdown notes with a frontmatter block, so Obsidian shows and edits
them as a table (apps/Software.base). This script is the only thing that reads
them; the build and the CI never parse the notes themselves.

  apps.py check   --root DIR               validate every note (seconds; CI runs it first)
  apps.py matrix  --root DIR               JSON list of spins for the CI build matrix
  apps.py table   --root DIR               Markdown table: app x spin (CI job summary)
  apps.py lists   --root DIR --spin NAME --out DIR
                                           what goes into one image (used inside the build)

Frontmatter is deliberately simple (no YAML library needed):
  key: value         key: [a, b, c]         # comment
"""
import argparse
import json
import sys
from pathlib import Path

EDITIONS = ["mini", "standard", "dx"]          # each edition includes the ones before it
HARDWARE = ["amd", "nvidia", "rog", "tuxedo"]
SOURCES = {
    "rpm": "installed with dnf into the image (id = package name)",
    "github-rpm": "newest RPM from a GitHub release (id = owner/repo, match = file pattern)",
    "flatpak": "installed from Flathub at first boot (id = app id)",
    "first-login": "installed per user at first login (id = known installer, see gladsheim-user-setup)",
    "menu": "NOT in the image: the app menu offers it, gladsheim-app downloads it into the user's home on request (id = known recipe) – for apps we may not redistribute",
    "build-step": "handled by its own build step (step = script name); listed for the overview",
}
FIRST_LOGIN_IDS = {"claude-code"}
MENU_IDS = {"claude-desktop", "vscode"}          # recipes in system_files/usr/bin/gladsheim-app
APP_KEYS = {"name", "source", "id", "edition", "hardware", "repo", "match", "step", "icon"}
SPIN_KEYS = {"image", "base", "fedora", "edition", "hardware"}


def parse_note(path):
    text = path.read_text(encoding="utf-8")
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        raise ValueError("no frontmatter (first line must be ---)")
    data = {}
    for n, raw in enumerate(lines[1:], start=2):
        line = raw.split(" #", 1)[0].rstrip()
        if line.strip() == "---":
            return data
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if ":" not in line:
            raise ValueError(f"line {n}: expected 'key: value'")
        key, value = (s.strip() for s in line.split(":", 1))
        if value.startswith("[") and value.endswith("]"):
            value = [v.strip().strip("'\"") for v in value[1:-1].split(",") if v.strip()]
        else:
            value = value.strip("'\"")
        data[key] = value
    raise ValueError("frontmatter not closed (missing second ---)")


def as_list(value):
    return value if isinstance(value, list) else [value]


def load(root):
    errors, apps, spins = [], {}, {}
    for path in sorted((root / "apps").glob("*.md")):
        try:
            a = parse_note(path)
        except ValueError as e:
            errors.append(f"{path.name}: {e}")
            continue
        where = path.name
        for key in sorted(set(a) - APP_KEYS):
            errors.append(f"{where}: unknown field '{key}'")
        for key in ("name", "source", "edition", "hardware"):
            if not a.get(key):
                errors.append(f"{where}: '{key}' missing")
        src = a.get("source")
        if src and src not in SOURCES:
            errors.append(f"{where}: source '{src}' not one of {', '.join(SOURCES)}")
        if src in ("rpm", "github-rpm", "flatpak", "first-login", "menu") and not a.get("id"):
            errors.append(f"{where}: source {src} needs 'id'")
        if src == "github-rpm" and not a.get("match"):
            errors.append(f"{where}: source github-rpm needs 'match' (file name pattern)")
        if src == "build-step" and not a.get("step"):
            errors.append(f"{where}: source build-step needs 'step'")
        if src == "first-login" and a.get("id") not in FIRST_LOGIN_IDS:
            errors.append(f"{where}: no first-login installer for '{a.get('id')}' (known: {', '.join(sorted(FIRST_LOGIN_IDS))})")
        if src == "menu" and a.get("id") not in MENU_IDS:
            errors.append(f"{where}: no menu recipe for '{a.get('id')}' (known: {', '.join(sorted(MENU_IDS))})")
        if a.get("edition") and a["edition"] not in EDITIONS:
            errors.append(f"{where}: edition '{a['edition']}' not one of {', '.join(EDITIONS)}")
        for hw in as_list(a.get("hardware", [])):
            if hw != "all" and hw not in HARDWARE:
                errors.append(f"{where}: hardware '{hw}' not 'all' or one of {', '.join(HARDWARE)}")
        apps[path.stem] = a
    for path in sorted((root / "spins").glob("*.md")):
        try:
            s = parse_note(path)
        except ValueError as e:
            errors.append(f"spins/{path.name}: {e}")
            continue
        where = f"spins/{path.name}"
        for key in sorted(set(s) - SPIN_KEYS):
            errors.append(f"{where}: unknown field '{key}'")
        for key in sorted(SPIN_KEYS):
            if not s.get(key):
                errors.append(f"{where}: '{key}' missing")
        if s.get("image") and s["image"] != path.stem:
            errors.append(f"{where}: image '{s['image']}' must equal the file name '{path.stem}'")
        if s.get("edition") and s["edition"] not in EDITIONS:
            errors.append(f"{where}: edition '{s['edition']}' not one of {', '.join(EDITIONS)}")
        if s.get("hardware") and s["hardware"] not in HARDWARE:
            errors.append(f"{where}: hardware '{s['hardware']}' not one of {', '.join(HARDWARE)}")
        if s.get("fedora") and not str(s["fedora"]).isdigit():
            errors.append(f"{where}: fedora must be a release number, e.g. 45")
        spins[path.stem] = s
    if not spins:
        errors.append("spins/: no spin notes")
    return apps, spins, errors


def included(app, spin):
    if EDITIONS.index(app["edition"]) > EDITIONS.index(spin["edition"]):
        return False
    hw = as_list(app["hardware"])
    return "all" in hw or spin["hardware"] in hw


def main():
    p = argparse.ArgumentParser()
    p.add_argument("cmd", choices=["check", "matrix", "table", "lists"])
    p.add_argument("--root", default=".")
    p.add_argument("--spin")
    p.add_argument("--out")
    args = p.parse_args()

    apps, spins, errors = load(Path(args.root))
    if errors:
        print("Software notes have errors:", file=sys.stderr)
        for e in errors:
            print(f"  - {e}", file=sys.stderr)
        sys.exit(1)

    if args.cmd == "check":
        print(f"OK: {len(apps)} apps, {len(spins)} spins")
        for name, s in spins.items():
            n = sum(included(a, s) for a in apps.values())
            print(f"  {name}: {n} apps ({s['edition']}, {s['hardware']}, {s['base']} {s['fedora']})")

    elif args.cmd == "matrix":
        print(json.dumps([{"spin": k, "image": s["image"], "base": s["base"], "fedora": s["fedora"]}
                          for k, s in spins.items()]))

    elif args.cmd == "table":
        names = list(spins)
        print("| App | Source | " + " | ".join(names) + " |")
        print("|---|---|" + "---|" * len(names))
        for key, a in sorted(apps.items(), key=lambda kv: kv[1]["name"].lower()):
            marks = ["✓" if included(a, spins[n]) else "" for n in names]
            print(f"| {a['name']} | {a['source']} | " + " | ".join(marks) + " |")

    elif args.cmd == "lists":
        if args.spin not in spins:
            sys.exit(f"unknown spin '{args.spin}' (have: {', '.join(spins)})")
        spin, out = spins[args.spin], Path(args.out)
        out.mkdir(parents=True, exist_ok=True)
        chosen = [a for a in apps.values() if included(a, spin)]
        (out / "rpm.txt").write_text("".join(f"{a['id']}\n" for a in sorted(
            (a for a in chosen if a["source"] == "rpm"), key=lambda a: a["id"])))
        (out / "flatpak.txt").write_text("".join(f"{a['id']}\n" for a in sorted(
            (a for a in chosen if a["source"] == "flatpak"), key=lambda a: a["id"])))
        (out / "first-login.txt").write_text("".join(f"{a['id']}\n" for a in sorted(
            (a for a in chosen if a["source"] == "first-login"), key=lambda a: a["id"])))
        (out / "menu.txt").write_text("".join(f"{a['id']}\n" for a in sorted(
            (a for a in chosen if a["source"] == "menu"), key=lambda a: a["id"])))
        (out / "github-rpm.txt").write_text("".join(f"{a['id']} {a['match']}\n" for a in sorted(
            (a for a in chosen if a["source"] == "github-rpm"), key=lambda a: a["id"])))
        (out / "build-steps.txt").write_text("".join(f"{a['step']}\n" for a in sorted(
            (a for a in chosen if a["source"] == "build-step"), key=lambda a: a["step"])))
        (out / "spin.env").write_text(
            f"SPIN={args.spin}\nIMAGE_NAME={spin['image']}\nEDITION={spin['edition']}\n"
            f"HARDWARE={spin['hardware']}\nFEDORA={spin['fedora']}\nBASE={spin['base']}\n")
        print(f"{args.spin}: {len(chosen)} apps")
        for f in sorted(out.iterdir()):
            print(f"--- {f.name}\n{f.read_text()}", end="")


if __name__ == "__main__":
    main()
