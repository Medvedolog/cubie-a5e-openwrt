#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Isolated experimental A527 HDMI port; do not modify validated NVMe/SPI builds.
set -Eeuo pipefail

[[ $# -eq 1 ]] || { echo "usage: $0 PATCH_DIR" >&2; exit 2; }
patch_dir=$1
repo=$(cd "$(dirname "$0")/.." && pwd)
upstream=7c167445a11da34a3abeb4d74d99dacbbc1cfb67
url=https://github.com/ut-slayer/orangepi-4a-mainline.git
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
git -C "$scratch" init -q
git -C "$scratch" remote add origin "$url"
git -C "$scratch" fetch --no-tags --depth=1 origin "$upstream"
git -C "$scratch" checkout --detach -q FETCH_HEAD
[[ "$(git -C "$scratch" rev-parse HEAD)" == "$upstream" ]] || {
    echo 'HDMI upstream SHA changed; refusing unpinned sources' >&2
    exit 2
}
test -d "$patch_dir"
count=0
while IFS= read -r prefix; do
    [[ -n "$prefix" && "$prefix" != \#* ]] || continue
    [[ "$prefix" =~ ^[0-9]{4}$ ]] || { echo "Bad patch ID $prefix" >&2; exit 2; }
    shopt -s nullglob
    matches=("$scratch"/patches/"$prefix"-*.patch)
    shopt -u nullglob
    [[ ${#matches[@]} -eq 1 ]] || {
        printf 'Expected one pinned upstream patch for %s; got %d\n' "$prefix" "${#matches[@]}" >&2
        exit 2
    }
    # Keep upstream author and license headers intact; preserve series order.
    printf -v num '%03d' "$((830 + count))"
    target="$patch_dir/$num-a5e-hdmi-$prefix.patch"
    test ! -e "$target"
    # Several upstream commits mix driver code with Orange Pi 4A DTS
    # changes. That board DTS must NEVER be applied to Radxa Cubie A5E.
    python3 - "${matches[0]}" "$target" <<'STRIP_FOREIGN_DTS'
from pathlib import Path
import re
import sys
patch = Path(sys.argv[1]).read_text()
chunks = re.split(r"(?=^diff --git )", patch, flags=re.MULTILINE)
head, *diffs = chunks
keep = [part for part in diffs if
        "sun55i-t527-orangepi-4a.dts" not in part.splitlines()[0]]
if not keep:
    raise SystemExit(f"No non-OPi4A kernel hunks in {sys.argv[1]}")
Path(sys.argv[2]).write_text(head + "".join(keep))
STRIP_FOREIGN_DTS
    count=$((count + 1))
done < "$repo/config/a5e-hdmi-upstream-patches.txt"
[[ $count -ge 35 && $count -le 70 ]] || { echo "unexpected HDMI patch count $count" >&2; exit 2; }
echo "Imported $count A523 DRM display patches from pinned $upstream"
echo "NOTE: these are port candidates, not a confirmed clean application to Linux 6.18.68"
