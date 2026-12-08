#!/usr/bin/bash
# Builds Kröhnkite (automatic tiling for KWin, a KWin script) from the commit
# pinned in versions.env – run in the Containerfile's "krohnkite" stage, so
# Node and TypeScript never end up in the image; only the finished script
# (plain QML + JavaScript) is copied over by 40-look.sh.
#   krohnkite.sh <out dir>    → <out dir>/krohnkite/ (a KWin/Script package)
# TypeScript comes from npm at exactly the version and checksum in upstream's
# package-lock.json (npm ci verifies the integrity hashes). The package layout
# follows upstream's Makefile/taskfile ("kwin-pkg").
set -euxo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=versions.env
source "${HERE}/versions.env"
OUT=${1:?usage: krohnkite.sh <out dir>}
SRC=/tmp/krohnkite

git init -q "${SRC}"
git -C "${SRC}" fetch -q --depth 1 "${KROHNKITE_REPO}" "${KROHNKITE_COMMIT}"
git -C "${SRC}" checkout -q FETCH_HEAD
test "$(git -C "${SRC}" rev-parse HEAD)" = "${KROHNKITE_COMMIT}"
cd "${SRC}"

npm ci --ignore-scripts --no-audit --no-fund
npx --no-install tsc -p .
test -s krohnkite.js

VER=$(node -p 'require("./package.json").version')
REV=$(git rev-parse HEAD | cut -c1-7)
PKG=${OUT}/krohnkite
mkdir -p "${PKG}/contents/ui" "${PKG}/contents/code" "${PKG}/contents/config"
sed -e "s/\$VER/${VER}/" -e "s/\$REV/${REV}/" res/metadata.json > "${PKG}/metadata.json"
cp res/main.qml res/config.ui res/popup.qml res/shortcuts.qml res/dbus.qml "${PKG}/contents/ui/"
cp krohnkite.js "${PKG}/contents/code/script.js"
cp res/main.js "${PKG}/contents/code/main.js"
cp res/config.xml "${PKG}/contents/config/main.xml"
cp -r translations/locale "${PKG}/contents/"
cp LICENSE "${PKG}/"

# The package must be what KWin expects
grep -q '"Id": "krohnkite"' "${PKG}/metadata.json"
grep -q '"KPackageStructure": "KWin/Script"' "${PKG}/metadata.json"
grep -q 'code/script.js' "${PKG}/contents/ui/main.qml"
if grep -n '\$VER\|\$REV' "${PKG}/metadata.json"; then exit 1; fi
echo "Kröhnkite ${VER} (${REV}) built"
