#!/usr/bin/bash
# Login screen: SDDM with sddm-astronaut-theme (clock, user + password field,
# session picker, power buttons) in Gladsheim's colours, with the Yggdrasil
# logo – instead of Fedora's Plasma Login Manager (Markus's choice,
# 2026-12-08; if login problems show up, SDDM is the first suspect).
# Taken over from Valhalla-Hyprland-Tuxedo's 50-login.sh. Unlike there, a
# theme that doesn't load FAILS the build: the login screen is the point.
# Runs after 40-look.sh (themes + logo installed); 60-system.sh enables SDDM.
# Also: the lock screen's backdrop and the default user picture (below).
set -euxo pipefail

# shellcheck source=../versions.env
source "${CTX}/build_files/versions.env"
die() { echo "::error::login screen: $*"; exit 1; }

# --- SDDM on Wayland, with KWin as the greeter's compositor --------------------
dnf5 -y install --setopt=install_weak_deps=False \
    --exclude=kernel --exclude=kernel-core --exclude='kernel-modules*' \
    sddm qt6-qtsvg qt6-qtvirtualkeyboard qt6-qtmultimedia qt6-qtdeclarative \
    ImageMagick jetbrains-mono-fonts python3
dnf5 -y install --setopt=install_weak_deps=False sddm-wayland-plasma \
    || echo "sddm-wayland-plasma not available – writing the Wayland setting ourselves"
if ! grep -rqs '^DisplayServer=wayland' /usr/lib/sddm/sddm.conf.d /etc/sddm.conf.d; then
    install -d /etc/sddm.conf.d
    cat > /etc/sddm.conf.d/10-gladsheim-wayland.conf <<'EOF'
# The greeter runs on KWin (Wayland) – Kinoite has no X server.
[General]
DisplayServer=wayland
GreeterEnvironment=QT_WAYLAND_SHELL_INTEGRATION=layer-shell

[Wayland]
CompositorCommand=kwin_wayland --drm --no-lockscreen --no-global-shortcuts --locale1
EOF
fi
grep -rqs '^DisplayServer=wayland' /usr/lib/sddm/sddm.conf.d /etc/sddm.conf.d
command -v kwin_wayland

# --- Theme, pinned to a commit ---------------------------------------------------
THEME=/usr/share/sddm/themes/gladsheim
SRC=/tmp/sddm-astronaut
git init -q "${SRC}"
git -C "${SRC}" fetch -q --depth 1 "${SDDM_THEME_REPO}" "${SDDM_THEME_COMMIT}"
git -C "${SRC}" checkout -q FETCH_HEAD
test "$(git -C "${SRC}" rev-parse HEAD)" = "${SDDM_THEME_COMMIT}"
[[ -f ${SRC}/Main.qml ]] || die "unexpected theme layout"

# Only the code and icons – not upstream's wallpapers and videos
install -d "${THEME}/Themes" "${THEME}/Backgrounds"
cp -a "${SRC}/Main.qml" "${SRC}/Components" "${SRC}/Assets" "${SRC}/LICENSE" "${THEME}/"
sed -e 's|^Name=.*|Name=Gladsheim|' \
    -e 's|^Description=.*|Description=Gladsheim login screen (sddm-astronaut-theme)|' \
    -e 's|^ConfigFile=.*|ConfigFile=Themes/gladsheim.conf|' \
    -e '/^Screenshot=/d' \
    "${SRC}/metadata.desktop" > "${THEME}/metadata.desktop"
grep -q '^QtVersion=6' "${THEME}/metadata.desktop" || die "theme is not a Qt 6 theme"

# Colours from the default theme
DEFAULT_SLUG=$(sed -n '2p' /usr/share/gladsheim/themes/index.tsv | cut -f1)
ENV=/usr/share/gladsheim/themes/env/${DEFAULT_SLUG}-dark.env
test -f "${ENV}"
# shellcheck source=/dev/null
source "${ENV}"
sed -e "s/@FG@/${FG}/g" -e "s/@BG@/${BG}/g" -e "s/@VIEW@/${VIEW}/g" -e "s/@DIM@/${DIM}/g" \
    -e "s/@RED@/${RED}/g" -e "s/@ACCENT@/${ACCENT}/g" -e "s/@ACCENT_FG@/${ACCENT_FG}/g" \
    -e "s/@CARD2@/${CARD2}/g" -e "s/@WALL_HALO@/${WALL_HALO}/g" \
    "${CTX}/build_files/sddm/gladsheim.conf.in" > "${THEME}/Themes/gladsheim.conf"
if grep -n '@[A-Z_0-9]*@' "${THEME}/Themes/gladsheim.conf"; then
    die "unfilled colour placeholders (above)"
fi

# The Yggdrasil logo, large and in the halo colour, between the clock and the
# name field. (Until build 3 it replaced the small user icon inside the name
# field, where it was too small to see – VM test 2026-12-08.) The logo SVG
# draws with currentColor, which Qt renders black, so the copy gets a real
# colour. LoginForm.qml is patched at a pinned upstream commit; the check
# below fails the build if upstream's layout ever stops matching.
LOGO=/usr/share/gladsheim/branding/gladsheim-logo-yggdrasil.svg
test -f "${LOGO}"
sed "s/currentColor/${WALL_HALO}/g" "${LOGO}" > "${THEME}/Assets/Logo.svg"
FORM=${THEME}/Components/LoginForm.qml
grep -c '^    Input {$' "${FORM}" | grep -qx 1 || die "LoginForm.qml: name field not found where expected"
awk '
    $0 == "    Input {" {
        print "    Image {"
        print "        id: gladsheimLogo"
        print "        // Gladsheim: the Yggdrasil logo above the name field"
        print "        source: Qt.resolvedUrl(\"../Assets/Logo.svg\")"
        print "        fillMode: Image.PreserveAspectFit"
        print "        Layout.alignment: Qt.AlignHCenter"
        print "        Layout.preferredHeight: root.height / 6"
        print "        Layout.preferredWidth: root.height / 6"
        print "        Layout.bottomMargin: root.height / 40"
        print "        sourceSize.width: 512"
        print "        sourceSize.height: 512"
        print "        smooth: true"
        print "    }"
        print ""
    }
    { print }' "${FORM}" > "${FORM}.new"
mv "${FORM}.new" "${FORM}"
grep -q 'Assets/Logo.svg' "${FORM}" || die "logo not added to LoginForm.qml"

# Background: the theme's backdrop colours (glow in the middle, dark edges)
# with the Yggdrasil logo as a big faint watermark in the halo colour, framing
# clock and form. (1100 px at 16 % was invisible under the form's blur – the
# blur is now off, see gladsheim.conf.in.)
magick -size 3840x2160 "radial-gradient:${WALL_GLOW}-${WALL_OUTER}" \
    \( -background none -density 1200 \
       \( "${LOGO}" -alpha set \) -fill "${WALL_HALO}" -colorize 100 -resize 1900x1900 \
       -channel A -evaluate multiply 0.12 +channel \) \
    -gravity center -composite -quality 90 "${THEME}/Backgrounds/gladsheim.jpg" \
    || die "background not drawn"
identify "${THEME}/Backgrounds/gladsheim.jpg"

# --- Lock screen (Plasma's own, after idle or Meta+L) ------------------------------
# Same backdrop as the login screen instead of the desktop wallpaper; its
# colours follow the user's theme by themselves. Plus the Yggdrasil logo as
# the default user picture: gold on a dark disc, set at the first login by
# gladsheim-first-look (KDE shell) for users without a picture.
install -Dm644 "${THEME}/Backgrounds/gladsheim.jpg" /usr/share/gladsheim/backgrounds/gladsheim-login.jpg
cat > /etc/xdg/kscreenlockerrc <<'EOF'
[Greeter]
WallpaperPlugin=org.kde.image

[Greeter][Wallpaper][org.kde.image][General]
Image=file:///usr/share/gladsheim/backgrounds/gladsheim-login.jpg
PreviewImage=file:///usr/share/gladsheim/backgrounds/gladsheim-login.jpg
EOF
magick -size 512x512 xc:none -fill "${BG}" -draw "circle 256,256 256,2" \
    \( -background none -density 600 "${THEME}/Assets/Logo.svg" -resize 340x340 \) \
    -gravity center -composite "PNG32:/usr/share/gladsheim/branding/gladsheim-avatar.png" \
    || die "user picture not drawn"
identify /usr/share/gladsheim/branding/gladsheim-avatar.png

# --- Load test: SDDM's greeter in test mode, without a screen ---------------------
# A theme with an error makes the greeter log "Fallback to embedded theme"; a
# theme that loads keeps running until the timeout stops it. The greeter only
# logs to stderr when stderr is a terminal – so it runs in a pseudo-terminal.
GREETER=$(command -v sddm-greeter-qt6 || true)
[[ -n ${GREETER} ]] || die "sddm-greeter-qt6 not found"
mkdir -p /tmp/sddm-test-runtime
chmod 700 /tmp/sddm-test-runtime
set +e
XDG_RUNTIME_DIR=/tmp/sddm-test-runtime QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software USER=root \
    python3 -c 'import os, pty, sys; sys.exit(os.waitstatus_to_exitcode(pty.spawn(sys.argv[1:])))' \
    timeout -k 5 20 "${GREETER}" --test-mode --theme "${THEME}" > /tmp/sddm-test.log 2>&1 < /dev/null
rc=$?
set -e
echo "--- sddm-greeter test mode (exit ${rc}; 124 = still running after 20 s) ---"
cat /tmp/sddm-test.log
echo "--- end of greeter output ---"
if grep -q 'Fallback to embedded theme' /tmp/sddm-test.log; then
    die "the theme failed to load in SDDM's test mode (errors above)"
fi
grep -q "Loading file://${THEME}/Main.qml" /tmp/sddm-test.log \
    || die "the greeter's log wasn't captured, so the test can't tell whether the theme loads"
((rc == 124)) || die "SDDM's greeter stopped on its own in test mode (exit ${rc})"
echo "Login theme loaded in SDDM's test mode without errors"

# --- Activate ----------------------------------------------------------------------
install -d /etc/sddm.conf.d
cat > /etc/sddm.conf.d/20-gladsheim-theme.conf <<'EOF'
[Theme]
Current=gladsheim
EOF
if grep -qE '^\s*Current=' /etc/sddm.conf 2>/dev/null; then
    sed -i -E 's/^\s*Current=.*/Current=gladsheim/' /etc/sddm.conf
fi
# Plasma (Wayland) preselected at the first login; SDDM remembers the choice after
SESSION=/usr/share/wayland-sessions/plasma.desktop
test -f "${SESSION}"
install -d /usr/share/gladsheim
printf '[Last]\nSession=%s\n' "${SESSION}" > /usr/share/gladsheim/sddm-state.conf
echo 'C /var/lib/sddm/state.conf 0600 sddm sddm - /usr/share/gladsheim/sddm-state.conf' \
    > /usr/lib/tmpfiles.d/gladsheim-sddm.conf
# --- No plasma-setup on installed systems --------------------------------------------
# Fedora 45 enables KDE's first-run assistant (plasma-setup.service): it makes
# SDDM log in as the user "plasma-setup" to create the first user. On systems
# that already have users it only fails ("Autologin failed!" at every boot –
# VM log and boot test, 2026-12-11). Off here; the ISO build will switch it on
# again for the first boot (first user on first boot, docs/lessons-learned §7).
if systemctl list-unit-files plasma-setup.service --no-legend 2>/dev/null | grep -q plasma-setup; then
    systemctl disable plasma-setup.service
    state=$(systemctl is-enabled plasma-setup.service 2>&1 || true)
    [[ ${state} != enabled ]] || die "plasma-setup.service is still enabled"
    echo "plasma-setup.service: ${state}"
fi
if grep -rqs -E '^\s*User=plasma-setup' /etc/sddm.conf /etc/sddm.conf.d /usr/lib/sddm/sddm.conf.d; then
    die "an SDDM config still logs in as plasma-setup"
fi

bash "${CTX}/build_files/component.sh" sddm-theme "${THEME}"
rm -rf "${SRC}" /tmp/sddm-test-runtime /tmp/sddm-test.log
echo "Login theme 'gladsheim' activated"
