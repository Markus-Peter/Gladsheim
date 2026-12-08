#!/usr/bin/bash
# Third-party package repos, only where the spin needs them.
set -euxo pipefail

# /opt is a symlink to /var/opt on atomic systems; RPMs that install into /opt
# (TCC, …) need the target to exist during the build. 60-system.sh moves
# everything to /usr/lib/opt afterwards.
mkdir -p /var/opt

# --- TUXEDO (TUXEDO spins only) ---------------------------------------------
if [[ ${HARDWARE} == tuxedo ]]; then
    FEDORA_REL=$(rpm -E %fedora)
    # TUXEDO publishes one repo per Fedora release and is sometimes late with
    # a new one. Use the newest release <= ours that actually exists.
    TUX_VER=""
    for v in $(seq "${FEDORA_REL}" -1 $((FEDORA_REL - 4))); do
        if curl -fsSL -o /dev/null "https://rpm.tuxedocomputers.com/fedora/${v}/x86_64/base/repodata/repomd.xml"; then
            TUX_VER="${v}"
            break
        fi
    done
    test -n "${TUX_VER}" || { echo "No TUXEDO repo for Fedora ${FEDORA_REL} or the 4 releases before it"; exit 1; }
    echo "Using TUXEDO repo for Fedora ${TUX_VER}"
    cat > /etc/yum.repos.d/tuxedo.repo <<EOF
[tuxedo]
name=TUXEDO Computers (Fedora ${TUX_VER})
baseurl=https://rpm.tuxedocomputers.com/fedora/${TUX_VER}/x86_64/base
enabled=1
gpgcheck=1
gpgkey=https://rpm.tuxedocomputers.com/fedora/${TUX_VER}/0x54840598.pub.asc
skip_if_unavailable=False
EOF
fi

dnf5 -y makecache
