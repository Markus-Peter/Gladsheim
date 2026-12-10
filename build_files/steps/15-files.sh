#!/usr/bin/bash
# File manager: Nautilus instead of Dolphin (Markus, 2026-12-10), with
# thumbnails for pictures, videos and PDFs, Space-bar previews (Sushi), phones
# (MTP) and Windows shares (SMB). File search: GNOME's LocalSearch for
# Nautilus; KDE's Baloo stays installed (Plasma needs its libraries) but is
# switched off – one indexer, not two.
# Runs after 05-codecs.sh: video thumbnails use the full ffmpeg.
set -euxo pipefail

# --- Dolphin out ------------------------------------------------------------------
# Only Dolphin and what needs it may go (no clean-up of shared libraries).
rpm -qa --qf '%{NAME}\n' | sort -u > /tmp/pkgs-before
if rpm -q dolphin >/dev/null 2>&1; then
    dnf5 -y remove --setopt=clean_requirements_on_remove=False dolphin
fi
rpm -qa --qf '%{NAME}\n' | sort -u > /tmp/pkgs-after
comm -23 /tmp/pkgs-before /tmp/pkgs-after > /tmp/pkgs-removed
cat /tmp/pkgs-removed
if grep -vE '^dolphin' /tmp/pkgs-removed > /tmp/pkgs-unexpected; then
    echo "::error::removing Dolphin took more with it:"
    cat /tmp/pkgs-unexpected
    exit 1
fi
rm -f /tmp/pkgs-before /tmp/pkgs-after /tmp/pkgs-removed /tmp/pkgs-unexpected

# --- Nautilus and its helpers ---------------------------------------------------------
dnf5 -y install --setopt=install_weak_deps=False \
    nautilus \
    sushi \
    localsearch \
    gvfs gvfs-mtp gvfs-smb \
    glycin-thumbnailer \
    ffmpegthumbnailer \
    papers-thumbnailer
rpm -q nautilus sushi localsearch gvfs-mtp gvfs-smb glycin-thumbnailer ffmpegthumbnailer papers-thumbnailer

# Thumbnails must exist for the common types, or Nautilus shows plain icons
# (Valhalla check). Output to files first: `| grep -q` with pipefail can fail.
cat /usr/share/thumbnailers/*.thumbnailer > /tmp/thumbnailers
for mime in image/png image/jpeg video/mp4 video/x-matroska application/pdf; do
    grep -q "${mime}" /tmp/thumbnailers || { echo "::error::no thumbnailer for ${mime}"; exit 1; }
done
rm -f /tmp/thumbnailers

# --- Nautilus is the file manager ----------------------------------------------------
# Folders, "show in folder", USB sticks … open Nautilus. /etc/xdg comes before
# the defaults in /usr/share, kde-mimeapps.list is the one Plasma reads first.
for f in /etc/xdg/kde-mimeapps.list /etc/xdg/mimeapps.list; do
    kwriteconfig6 --file "${f}" --group "Default Applications" --key inode/directory org.gnome.Nautilus.desktop
    kwriteconfig6 --file "${f}" --group "Added Associations" --key inode/directory org.gnome.Nautilus.desktop
done
grep -n inode/directory /etc/xdg/kde-mimeapps.list /etc/xdg/mimeapps.list
test -f /usr/share/applications/org.gnome.Nautilus.desktop
# "Show in folder" from other apps goes through this D-Bus name
grep -rlq 'org.freedesktop.FileManager1' /usr/share/dbus-1/services/ \
    || { echo "::error::no org.freedesktop.FileManager1 service (Nautilus)"; exit 1; }

# --- Search: LocalSearch on, Baloo off ------------------------------------------------
# Baloo off for every user (they can switch it on again in System Settings →
# Search → File Search).
kwriteconfig6 --file /etc/xdg/baloofilerc --group "Basic Settings" --key "Indexing-Enabled" false
cat /etc/xdg/baloofilerc
# LocalSearch's indexer normally starts with a GNOME session only – start it
# with Plasma too, so Nautilus finds files right away (it also starts on demand).
unit=$(find /usr/lib/systemd/user -maxdepth 1 -name 'localsearch*.service' ! -name '*@*' | sort | head -n1)
if [[ -n ${unit} ]]; then
    install -d /usr/lib/systemd/user/plasma-workspace.target.wants
    ln -sf "../$(basename "${unit}")" "/usr/lib/systemd/user/plasma-workspace.target.wants/$(basename "${unit}")"
    echo "LocalSearch starts with Plasma: $(basename "${unit}")"
else
    echo "::warning::no LocalSearch user unit found – it will only start when Nautilus asks for it"
fi

# The desktop must still be complete (SDDM comes later, in 55-login.sh)
CHECK_DESKTOP_SKIP="sddm" bash "${CTX}/build_files/check-desktop.sh"
