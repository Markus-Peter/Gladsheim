#!/usr/bin/bash
# Tags files with a user.component xattr. When the image is rechunked,
# rpm-ostree puts files with the same component into their own layer instead
# of the catch-all layer for files that don't belong to a package.
#   component.sh <name> <path>...
set -euo pipefail
name=$1; shift
for path in "$@"; do
    # regular files and directories only (user xattrs aren't allowed on symlinks)
    find "${path}" \( -type f -o -type d \) -exec setfattr -n user.component -v "${name}" {} +
    echo "component ${name}: $(find "${path}" -type f | wc -l) files under ${path}"
done
