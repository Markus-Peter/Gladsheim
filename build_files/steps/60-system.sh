#!/usr/bin/bash
# System files, /opt relocation, login screen, services, signing policy,
# os-release, cleanup. Parts taken over from Valhalla-COSMIC's 60-system.sh.
set -euxo pipefail

# --- Copy system_files into the image ---------------------------------------
cp -a "${CTX}/system_files/." /
chmod +x /usr/libexec/gladsheim-*

# The spin's lists for the first-boot / first-login helpers
install -Dm644 "${LISTS}/flatpak.txt"     /usr/share/gladsheim/flatpaks.txt
install -Dm644 "${LISTS}/first-login.txt" /usr/share/gladsheim/first-login.txt
install -Dm644 "${LISTS}/spin.env"        /usr/share/gladsheim/spin.env
install -Dm644 "${LISTS}/menu.txt"        /usr/share/gladsheim/menu.txt

# Apps the image may not include (licences): "click to install" entries in
# the app menu; gladsheim-app fetches them into the user's home on request.
chmod +x /usr/bin/gladsheim-app
/usr/bin/gladsheim-app write-menu /usr/share/applications < "${LISTS}/menu.txt"
# …and nothing of them in the image itself
for p in claude-desktop claude-desktop-unofficial code; do
    if rpm -q "${p}" >/dev/null 2>&1; then echo "::error::${p} must not be in the image"; exit 1; fi
done

# --- /opt → /usr/lib/opt ----------------------------------------------------
# On atomic systems /opt -> /var/opt, and /var is NOT updated by image updates.
# Move everything RPMs put there into /usr and link it back at boot.
if [[ -d /var/opt ]] && [[ -n "$(ls -A /var/opt)" ]]; then
    mkdir -p /usr/lib/opt
    echo "d /var/opt 0755 root root -" > /usr/lib/tmpfiles.d/gladsheim-opt.conf
    for dir in /var/opt/*; do
        name=$(basename "${dir}")
        mv "${dir}" "/usr/lib/opt/${name}"
        echo "L+ /var/opt/${name} - - - - /usr/lib/opt/${name}" >> /usr/lib/tmpfiles.d/gladsheim-opt.conf
    done
    cat /usr/lib/tmpfiles.d/gladsheim-opt.conf
    # SELinux: label /usr/lib/opt like /opt, or services there may not start
    # (Valhalla: TCC's tccd failed with "denied { entrypoint }" as lib_t)
    dnf5 -y install --setopt=install_weak_deps=False policycoreutils-python-utils
    semanage fcontext -a -e /opt /usr/lib/opt
fi

# --- TUXEDO services ----------------------------------------------------------
if [[ ${HARDWARE} == tuxedo ]]; then
    TCCD=/usr/lib/opt/tuxedo-control-center/resources/dist/tuxedo-control-center/data/service/tccd
    LABEL=$(matchpathcon -n "${TCCD}")
    echo "tccd will be labelled: ${LABEL}"
    if [[ "${LABEL}" == *":lib_t:"* ]]; then
        echo "::error::tccd would still be labelled lib_t – TCC service would not start"
        exit 1
    fi
    # TCC lives in /usr/lib/opt now, so rpm-ostree can't match it to its
    # package when rechunking; give it a layer of its own
    bash "${CTX}/build_files/component.sh" tuxedo-control-center /usr/lib/opt/tuxedo-control-center
    systemctl enable tccd.service tccd-sleep.service
fi

# --- Login screen -----------------------------------------------------------
# Fedora enables the display manager at install time, not in the image.
# Systems that arrive via `bootc switch` (e.g. from Valhalla COSMIC with its
# greeter) would otherwise boot to a text console. Fedora's KDE default since
# Fedora 44 is Plasma Login Manager; Gladsheim uses SDDM with its own theme
# instead (55-login.sh – Markus's choice 2026-12-08).
bash "${CTX}/build_files/check-desktop.sh"
systemctl enable --force sddm.service
systemctl set-default graphical.target
ls -l /etc/systemd/system/display-manager.service
DM=$(readlink /etc/systemd/system/display-manager.service)
[[ ${DM} == *sddm.service ]] || { echo "::error::display manager is ${DM}, not SDDM"; exit 1; }

# --- Language and keyboard ----------------------------------------------------
# English system language, German keyboard everywhere: console and disk
# password prompt (vconsole.conf), login screen (X11 config), new KDE users.
# Machines that already have their own (installer, localectl) keep it – /etc
# changes made on the machine win over the image's defaults.
echo 'LANG=en_US.UTF-8' > /etc/locale.conf
printf 'KEYMAP=de\nXKBLAYOUT=de\n' > /etc/vconsole.conf
mkdir -p /etc/X11/xorg.conf.d
cat > /etc/X11/xorg.conf.d/00-keyboard.conf <<'EOF'
# Gladsheim default: German keyboard. Changed by Anaconda / localectl as usual.
Section "InputClass"
        Identifier "system-keyboard"
        MatchIsKeyboard "on"
        Option "XkbLayout" "de"
EndSection
EOF

# --- Services ---------------------------------------------------------------
# Flathub (unfiltered, full codecs) instead of Fedora's remote, plus the
# spin's Flatpaks – from a timer 2 minutes after boot, not as part of the boot
# (as a boot service it held the boot open while ~1 GB downloaded; boot test
# 2026-12-11). It repeats every 6 hours until it has succeeded for the list.
systemctl disable gladsheim-flathub.service 2>/dev/null || true
systemctl enable gladsheim-flathub.timer
[[ $(systemctl is-enabled gladsheim-flathub.service 2>&1 || true) != enabled ]]
if [[ -f /usr/lib/systemd/system/flatpak-add-fedora-repos.service ]]; then
    systemctl mask flatpak-add-fedora-repos.service
fi
# Per-user setup at login (Claude Code CLI, …) for every user
systemctl --global enable gladsheim-user-setup.service
systemctl --global enable gladsheim-app-update.timer
# Automatic updates: download + stage in the background, applied on the next
# reboot you choose (never reboots on its own)
if [[ -f /etc/rpm-ostreed.conf ]] && grep -qE '^#?AutomaticUpdatePolicy=' /etc/rpm-ostreed.conf; then
    sed -i -E 's/^#?AutomaticUpdatePolicy=.*/AutomaticUpdatePolicy=stage/' /etc/rpm-ostreed.conf
else
    printf '[Daemon]\nAutomaticUpdatePolicy=stage\n' > /etc/rpm-ostreed.conf
fi
systemctl enable rpm-ostreed-automatic.timer

# --- Image signature policy -------------------------------------------------
IMAGE_VENDOR=${IMAGE_VENDOR,,}   # registry paths are lowercase
if [[ -f "${CTX}/cosign.pub" ]]; then
    install -Dm644 "${CTX}/cosign.pub" "/etc/pki/containers/${IMAGE_NAME}.pub"
    cat > "/etc/containers/registries.d/${IMAGE_NAME}.yaml" <<EOF
docker:
  ghcr.io/${IMAGE_VENDOR}/${IMAGE_NAME}:
    use-sigstore-attachments: true
EOF
    POLICY=/etc/containers/policy.json
    command -v jq >/dev/null || dnf5 -y install --setopt=install_weak_deps=False jq
    if [[ ! -f "${POLICY}" ]]; then
        if [[ -f /usr/share/containers/policy.json ]]; then
            cp /usr/share/containers/policy.json "${POLICY}"
        else
            echo '{"default":[{"type":"insecureAcceptAnything"}],"transports":{"docker":{}}}' > "${POLICY}"
        fi
    fi
    jq --arg img "ghcr.io/${IMAGE_VENDOR}/${IMAGE_NAME}" \
       --arg key "/etc/pki/containers/${IMAGE_NAME}.pub" \
       '.transports.docker[$img] = [{"type":"sigstoreSigned","keyPath":$key,"signedIdentity":{"type":"matchRepository"}}]' \
       "${POLICY}" > /tmp/policy.json
    mv /tmp/policy.json "${POLICY}"
fi

# --- No Fedora logos ---------------------------------------------------------
# Fedora's trademark guidelines: a derived system uses generic-logos (neutral
# artwork under the same file names) instead of fedora-logos. The desktop
# check proves the swap took nothing of KDE with it (no --allowerasing).
if rpm -q fedora-logos >/dev/null 2>&1; then
    dnf5 -y swap fedora-logos generic-logos
fi
rpm -q generic-logos
if rpm -q fedora-logos >/dev/null 2>&1; then
    echo "::error::fedora-logos is still installed"; exit 1
fi
bash "${CTX}/build_files/check-desktop.sh"

# --- os-release ---------------------------------------------------------------
# PRETTY_NAME leads with Gladsheim and says what it is based on (Fedora's
# trademark guidelines allow "based on Fedora"). NAME and ID stay fedora:
# dnf, bootc and the package repos rely on them. LOGO = the Yggdrasil icon.
echo "os-release from the base image:"; cat /usr/lib/os-release
# Version = Gladsheim's own (Fedora major + build date, from CI) plus the
# milestone word until 1.0; VERSION_ID stays Fedora's "45" (dnf, repos).
MILESTONE=alpha
GVERSION=${IMAGE_VERSION:-dev}
sed -i -E \
    -e "s/^VARIANT=.*/VARIANT=\"Gladsheim\"/" \
    -e "s/^VARIANT_ID=.*/VARIANT_ID=${IMAGE_NAME}/" \
    -e "s/^PRETTY_NAME=.*/PRETTY_NAME=\"Gladsheim ${GVERSION} ${MILESTONE} (based on Fedora)\"/" \
    -e "s/^VERSION=.*/VERSION=\"${GVERSION} ${MILESTONE}\"/" \
    -e '/^IMAGE_VERSION=/d' \
    -e 's/^LOGO=.*/LOGO=gladsheim-logo/' \
    -e 's#^HOME_URL=.*#HOME_URL="https://github.com/Markus-Peter/Gladsheim"#' \
    -e 's#^DOCUMENTATION_URL=.*#DOCUMENTATION_URL="https://github.com/Markus-Peter/Gladsheim"#' \
    -e 's#^BUG_REPORT_URL=.*#BUG_REPORT_URL="https://github.com/Markus-Peter/Gladsheim/issues"#' \
    /usr/lib/os-release
echo "IMAGE_VERSION=\"${GVERSION}\"" >> /usr/lib/os-release
cat /usr/lib/os-release
grep -q '^PRETTY_NAME="Gladsheim .* (based on Fedora)"$' /usr/lib/os-release
grep -qx "VERSION=\"${GVERSION} ${MILESTONE}\"" /usr/lib/os-release
grep -qx "IMAGE_VERSION=\"${GVERSION}\"" /usr/lib/os-release
grep -qx 'VERSION_ID=45' /usr/lib/os-release
grep -q '^ID=fedora$' /usr/lib/os-release
grep -q '^LOGO=gladsheim-logo$' /usr/lib/os-release
test -f /usr/share/icons/hicolor/scalable/apps/gladsheim-logo.svg

# --- Cleanup ----------------------------------------------------------------
bash "${CTX}/build_files/check-desktop.sh"
dnf5 clean all
rm -rf /var/log/dnf5* /var/lib/dnf /tmp/* || true
