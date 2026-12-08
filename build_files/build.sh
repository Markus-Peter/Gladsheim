#!/usr/bin/bash
# Runs every numbered step in order. Each step is a standalone script and
# decides itself whether it applies to this spin (spin.env).
set -euo pipefail

export CTX=/ctx LISTS=/lists
set -a
# shellcheck source=/dev/null
source "${LISTS}/spin.env"
set +a
export IMAGE_VENDOR=${IMAGE_VENDOR:-markus-peter}

echo "Spin ${SPIN}: image ${IMAGE_NAME}, edition ${EDITION}, hardware ${HARDWARE}, ${BASE} ${FEDORA}"
for step in "${CTX}"/build_files/steps/*.sh; do
    echo "::group::==> $(basename "${step}")"
    bash "${step}"
    echo "::endgroup::"
done

echo "==> Build finished"
