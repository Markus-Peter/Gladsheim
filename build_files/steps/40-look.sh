#!/usr/bin/bash
# The Gladsheim look: themes (Markus-Peter/themes) and the KDE shell
# (Markus-Peter/Gladsheim-KDE-shell), each at the commit pinned in
# versions.env, plus the defaults every new user starts with.
set -euxo pipefail

# shellcheck source=../versions.env
source "${CTX}/build_files/versions.env"
command -v git >/dev/null || dnf5 -y install --setopt=install_weak_deps=False git

fetch() { # <repo url> <commit> <dir>
    git init -q "$3"
    git -C "$3" fetch -q --depth 1 "$1" "$2"
    git -C "$3" checkout -q FETCH_HEAD
    test "$(git -C "$3" rev-parse HEAD)" = "$2"
}
fetch "${THEMES_REPO}" "${THEMES_COMMIT}" /tmp/themes
fetch "${KDE_SHELL_REPO}" "${KDE_SHELL_COMMIT}" /tmp/kde-shell

# --- Themes ---------------------------------------------------------------------
DIST=/tmp/themes/dist
mkdir -p /usr/share/gladsheim/themes /usr/share/color-schemes /usr/share/konsole
cp -a "${DIST}/." /usr/share/gladsheim/themes/
install -m644 "${DIST}"/kde/*.colors /usr/share/color-schemes/
install -m644 "${DIST}"/konsole/*.colorscheme /usr/share/konsole/

# The Yggdrasil logo (boot menu, boot splash, os-release LOGO icon)
install -Dm644 /tmp/themes/branding/gladsheim-logo-yggdrasil.svg \
    /usr/share/gladsheim/branding/gladsheim-logo-yggdrasil.svg
install -Dm644 /tmp/themes/branding/gladsheim-logo-yggdrasil.svg \
    /usr/share/icons/hicolor/scalable/apps/gladsheim-logo.svg

DEFAULT_ID=$(sed -n '2p' "${DIST}/index.tsv" | cut -f3)
echo "Default theme: ${DEFAULT_ID}"
test -f "/usr/share/color-schemes/${DEFAULT_ID}.colors"

# --- KDE shell --------------------------------------------------------------------
bash /tmp/kde-shell/install.sh /
for f in /usr/bin/gladsheim-theme /usr/bin/gladsheim-layout /usr/bin/gladsheim-buttons \
         /usr/libexec/gladsheim-theme-apps /usr/lib/systemd/user/gladsheim-theme-apps.path \
         /usr/libexec/gladsheim-clip-to-jdownloader \
         /usr/lib/systemd/user/plasma-workspace.target.wants/gladsheim-clip-to-jdownloader.service \
         /usr/bin/gladsheim-caffeine /usr/bin/gladsheim-remind /usr/bin/gladsheim-tiling \
         /usr/libexec/gladsheim-first-look /usr/share/gladsheim/layouts/top.js \
         /usr/share/gladsheim/layouts/bottom.js /etc/xdg/autostart/gladsheim-first-look.desktop \
         /usr/share/plasma/plasmoids/org.gladsheim.center/metadata.json; do
    test -e "${f}"
done

# --- Firefox: allow the theme's colour file, Firefox's own start page -------------
# Firefox ignores the KDE colours; gladsheim-theme (KDE shell) writes the
# palette into userChrome.css/userContent.css of each profile, which Firefox
# only reads with this pref. Home page: Firefox Home instead of Fedora's start
# page ("based on Fedora", not Fedora). Both only defaults – users can change.
# (python3: also needed at run time by gladsheim-theme-apps)
dnf5 -y install --setopt=install_weak_deps=False python3
if rpm -q firefox >/dev/null 2>&1; then
    install -d /etc/firefox/policies
    cat > /etc/firefox/policies/policies.json <<'EOF'
{
  "policies": {
    "Preferences": {
      "toolkit.legacyUserProfileCustomizations.stylesheets": { "Value": true, "Status": "default" },
      "browser.startup.homepage": { "Value": "about:home", "Status": "default" }
    }
  }
}
EOF
    python3 -m json.tool /etc/firefox/policies/policies.json >/dev/null
    # A policies.json in Firefox's distribution folder would win – merge into it
    for d in /usr/lib64/firefox/distribution /usr/lib/firefox/distribution; do
        if [[ -f ${d}/policies.json ]]; then
            python3 - "${d}/policies.json" /etc/firefox/policies/policies.json <<'PY'
import json, sys
dist, ours = sys.argv[1], sys.argv[2]
a = json.load(open(dist)); b = json.load(open(ours))
prefs = a.setdefault("policies", {}).setdefault("Preferences", {})
prefs.update(b["policies"]["Preferences"])
json.dump(a, open(dist, "w"), indent=2)
print("merged into", dist)
PY
        fi
    done
else
    echo "::warning::Firefox not in the image – no Firefox policies written"
fi

# --- Kröhnkite: automatic tiling, off until switched on ---------------------------
# Built in the Containerfile's "krohnkite" stage (pinned commit, see
# build_files/krohnkite.sh); the Center widget's tiling toggle and
# gladsheim-tiling switch it on and off.
test -f /krohnkite/krohnkite/metadata.json
rm -rf /usr/share/kwin/scripts/krohnkite
install -d /usr/share/kwin/scripts
cp -r /krohnkite/krohnkite /usr/share/kwin/scripts/krohnkite
chmod -R u=rwX,go=rX /usr/share/kwin/scripts/krohnkite
test -f /usr/share/kwin/scripts/krohnkite/contents/code/script.js

# --- Defaults for every user ---------------------------------------------------------
# Colours: the default scheme's colours in the system kdeglobals, so even the
# very first login (before gladsheim-first-look runs) is in Gladsheim blue
{
    grep -v -E '^(Name|ColorScheme)=' "/usr/share/color-schemes/${DEFAULT_ID}.colors" \
        | sed "s/^\[General\]$/[General]\nColorScheme=${DEFAULT_ID}/"
} > /etc/xdg/kdeglobals
grep -q "^ColorScheme=${DEFAULT_ID}$" /etc/xdg/kdeglobals

# Window buttons right (Windows style), 4 workspaces in a row
cat > /etc/xdg/kwinrc <<'EOF'
[org.kde.kdecoration2]
ButtonsOnLeft=M
ButtonsOnRight=IAX

[Desktops]
Number=4
Rows=1
EOF

# Konsole: the Gladsheim profile with the default colours
cat > /usr/share/konsole/Gladsheim.profile <<EOF
[Appearance]
ColorScheme=${DEFAULT_ID}

[General]
Name=Gladsheim
Parent=FALLBACK/
EOF
printf '[Desktop Entry]\nDefaultProfile=Gladsheim.profile\n' > /etc/xdg/konsolerc

# What went into the image
echo "themes ${THEMES_COMMIT}" > /usr/share/gladsheim/look-versions
echo "kde-shell ${KDE_SHELL_COMMIT}" >> /usr/share/gladsheim/look-versions
rm -rf /tmp/themes /tmp/kde-shell
