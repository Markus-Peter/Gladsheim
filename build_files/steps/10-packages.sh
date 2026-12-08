#!/usr/bin/bash
# RPMs from the app notes (source: rpm) for this spin – one dnf transaction.
# Hardware packages that need a build step first (TCC needs the drivers) are
# installed by that step instead; it removes them from the list here.
set -euxo pipefail

mapfile -t PKGS < <(grep -v '^\s*$' "${LISTS}/rpm.txt" || true)

# Installed by 20-hw-tuxedo.sh after the driver build
SKIP=" tuxedo-control-center "
LIST=()
for p in "${PKGS[@]}"; do
    if [[ ${SKIP} != *" ${p} "* ]]; then
        LIST+=("${p}")
    fi
done

if (( ${#LIST[@]} )); then
    echo "Installing ${#LIST[@]} packages: ${LIST[*]}"
    dnf5 -y install --setopt=install_weak_deps=False "${LIST[@]}"
    rpm -q "${LIST[@]}"
else
    echo "No RPMs for this spin"
fi
