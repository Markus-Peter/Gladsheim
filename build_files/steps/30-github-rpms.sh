#!/usr/bin/bash
# RPMs from GitHub releases (source: github-rpm), e.g. Claude Desktop.
# Always the latest release. Not fatal: a renamed release file or a GitHub
# rate limit shouldn't cost a whole build – it warns instead.
set -euxo pipefail

AUTH=()
if [[ -s /run/secrets/GITHUB_TOKEN ]]; then
    AUTH=(-H "Authorization: Bearer $(cat /run/secrets/GITHUB_TOKEN)")
fi

while read -r repo pattern; do
    [[ -n ${repo} ]] || continue
    url=""
    if curl -fsSL "${AUTH[@]}" "https://api.github.com/repos/${repo}/releases/latest" > /tmp/release.json; then
        grep -oE '"browser_download_url": *"[^"]+"' /tmp/release.json | cut -d'"' -f4 > /tmp/assets.txt || true
        url=$(grep -E "${pattern}" /tmp/assets.txt | head -n1 || true)
    fi
    if [[ -n ${url} ]]; then
        echo "${repo}: ${url}"
        dnf5 -y install --setopt=install_weak_deps=False "${url}" \
            || echo "::warning::${repo}: install failed – not in the image"
    else
        echo "::warning::${repo}: no release file matching ${pattern} – not in the image"
    fi
done < "${LISTS}/github-rpm.txt"
rm -f /tmp/release.json /tmp/assets.txt
