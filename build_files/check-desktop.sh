#!/usr/bin/bash
# Fails the build if any core part of the KDE desktop has gone missing.
# Package swaps/removals can silently take Plasma down with them.
set -euo pipefail

CORE=(
    plasma-workspace plasma-desktop kwin sddm
    xdg-desktop-portal-kde
    mesa-dri-drivers mesa-vulkan-drivers
    NetworkManager pipewire flatpak bootc
)

# CHECK_DESKTOP_SKIP="pkg …": parts not installed yet at that step (e.g. sddm
# before 55-login.sh)
SKIP=" ${CHECK_DESKTOP_SKIP:-} "
missing=()
for p in "${CORE[@]}"; do
    [[ ${SKIP} == *" ${p} "* ]] && continue
    rpm -q --whatprovides "${p}" >/dev/null 2>&1 || missing+=("${p}")
done

if ((${#missing[@]})); then
    echo "::error::Core desktop packages missing: ${missing[*]}"
    exit 1
fi
echo "Desktop check OK (${#CORE[@]} core packages present)"
