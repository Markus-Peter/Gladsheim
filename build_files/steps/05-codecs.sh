#!/usr/bin/bash
# Full multimedia codecs – Fedora ships only the patent-free subsets (no
# H.264/H.265/AAC in its ffmpeg and GStreamer). From RPM Fusion, the recipe
# proven in Valhalla-COSMIC's 10-codecs.sh (lessons in docs/lessons-learned.md
# §2): full ffmpeg, the "freeworld"/ugly/libav GStreamer plugins, video
# thumbnails in Dolphin, and hardware H.264/H.265 decoding as best effort.
# Runs before 10-packages.sh so later steps see the final library set.
set -euxo pipefail

FEDORA_REL=$(rpm -E %fedora)

# --- RPM Fusion free + nonfree --------------------------------------------------------
# NOT the "tainted" repo: libdvdcss (circumvents DVD copy protection) stays
# out of the public image – decision 2026-12-09.
dnf5 -y install \
    "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_REL}.noarch.rpm" \
    "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${FEDORA_REL}.noarch.rpm"
rpm -q rpmfusion-free-release rpmfusion-nonfree-release

# Bring the base image's packages to the current repo versions first, so RPM
# Fusion's builds match them. Kernel excluded: a second kernel breaks bootc,
# and the TUXEDO modules are built for the image's kernel.
dnf5 -y upgrade --refresh --exclude='kernel*'

rpm -qa --qf '%{NAME}\n' | sort -u > /tmp/pkgs-before

# --- ffmpeg-free → ffmpeg ---------------------------------------------------------
# RPM Fusion's documented swap; --allowerasing is needed to replace the *-free
# libraries. Guard below: only *-free packages may disappear.
dnf5 -y swap ffmpeg-free ffmpeg --allowerasing

dnf5 -y install --setopt=install_weak_deps=False \
    gstreamer1-plugins-bad-freeworld \
    gstreamer1-plugins-ugly \
    gstreamer1-plugin-libav \
    ffmpegthumbs

# --- Hardware H.264/H.265 decoding (mesa freeworld) – best effort ----------------
# Since Fedora 44 VA-API lives in mesa-dri-drivers and RPM Fusion's freeworld
# build conflicts with it; forcing the swap erased the whole graphics stack in
# Valhalla. Try it cleanly, NEVER with --allowerasing. Without it AV1/VP9 are
# still hardware-decoded and H.264/H.265 run on the CPU.
if dnf5 -y swap mesa-dri-drivers mesa-va-drivers-freeworld; then
    echo "mesa freeworld installed"
else
    echo "::warning::mesa-va-drivers-freeworld not installable cleanly – keeping Fedora mesa (H.264/H.265 decoding on the CPU)"
fi

# --- Checks ---------------------------------------------------------------------
rpm -q ffmpeg gstreamer1-plugins-bad-freeworld gstreamer1-plugins-ugly gstreamer1-plugin-libav ffmpegthumbs
if rpm -q libdvdcss >/dev/null 2>&1; then echo "::error::libdvdcss must not be in the image"; exit 1; fi
if rpm -q ffmpeg-free >/dev/null 2>&1; then
    echo "::error::ffmpeg-free is still installed"; exit 1
fi
# (output to a file first: `| grep -q` with pipefail can fail on SIGPIPE)
ffmpeg -hide_banner -encoders > /tmp/ffmpeg-encoders 2>/dev/null
grep -q libx264 /tmp/ffmpeg-encoders || { echo "::error::ffmpeg has no H.264 encoder (libx264)"; exit 1; }
grep -q libx265 /tmp/ffmpeg-encoders || { echo "::error::ffmpeg has no H.265 encoder (libx265)"; exit 1; }
rm -f /tmp/ffmpeg-encoders

# Nothing but the *-free libraries (and the swapped mesa package) may have
# been removed by the swaps
rpm -qa --qf '%{NAME}\n' | sort -u > /tmp/pkgs-after
comm -23 /tmp/pkgs-before /tmp/pkgs-after > /tmp/pkgs-removed
cat /tmp/pkgs-removed
if grep -vE -- '-free($|-)|^mesa-dri-drivers$|^mesa-va-drivers$' /tmp/pkgs-removed > /tmp/pkgs-unexpected; then
    echo "::error::the codec swaps removed more than the *-free libraries:"
    cat /tmp/pkgs-unexpected
    exit 1
fi
rm -f /tmp/pkgs-before /tmp/pkgs-after /tmp/pkgs-removed /tmp/pkgs-unexpected

# The desktop must still be complete (SDDM comes later, in 55-login.sh)
CHECK_DESKTOP_SKIP="sddm" bash "${CTX}/build_files/check-desktop.sh"
