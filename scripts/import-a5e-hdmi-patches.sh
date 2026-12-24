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
# The pinned OpenWrt 805 patch provides a two-cell vendor IOMMU node.
# HDMI patch 0025 adds the one-cell node for the sun50i driver instead.
# In this experimental tree, drop only the former node hunk, preserving
# 805's PCIe/USB-C nodes. Refuse an unexpected layout instead of guessing.
python3 - "$patch_dir/805-arm64-dts-allwinner-sun55i-a523-add-iommu-and-PCIe-U.patch" <<'HDMI_IOMMU_REBASE'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
patch = path.read_text()
hunks = list(re.finditer(r"^@@ .*?(?=^@@ |\Z)", patch, re.M | re.S))
hits = [h for h in hunks if re.search(r"^\+\tiommu: iommu@2010000 \{$", h[0], re.M)]
if len(hits) != 1:
    raise SystemExit("Expected one vendor IOMMU hunk in pinned OpenWrt patch 805")
hunk = hits[0]
added = [line for line in hunk[0].splitlines() if line.startswith("+")]
if len(added) != 11 or "\t\t#iommu-cells = <2>;" not in hunk[0]:
    raise SystemExit("OpenWrt IOMMU hunk changed; review HDMI port before building")
body = patch[:hunk.start()] + patch[hunk.end():]
# Correct new-side line offsets for the removed insertions.
body, count = re.subn(r"^(@@ -902,6 \+)914(,78 @@)$", r"\g<1>903\2", body, flags=re.M)
if count != 1 or "+pcie: pcie@4800000 {" not in body or "+combophy: phy@4f00000 {" not in body:
    raise SystemExit("OpenWrt 805 PCIe/USB-C hunk changed; review HDMI port")
body = body.replace("84 +++++++++++++++++++", "73 +++++++++++++++++").replace("84 insertions(+)", "73 insertions(+)")
path.write_text(body)
HDMI_IOMMU_REBASE
# The older Armbian hunk anchored the controller on a tail shared by
# different subtrees. On this pinned HDMI stack patch could apply it
# with fuzz under /thermal-zones, leaving an unusable register address.
# Anchor the same node on the unique SoC bus header in this SD build.
python3 - "$patch_dir/823-sun55i-a523-cpu-ccu-04-dtsi-clocks.patch" <<'HDMI_CPU_CCU_REBASE'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
patch = path.read_text()
start = patch.index("@@ -1463,6 +1472,18 @@")
end = patch.index("\n-- \n", start)
old = patch[start:end]
node = "\n".join(line for line in old.splitlines() if line.startswith("+"))
if len(node.splitlines()) != 12 or "+\t\tcpu_ccu: clock-controller@8817000 {" not in node:
    raise SystemExit("Pin changed: review the CPU CCU DTS hunk")
bus = """@@ -117,10 +126,22 @@
 \tsoc {
 \t\tcompatible = "simple-bus";
 \t\t#address-cells = <1>;
 \t\t#size-cells = <1>;
 \t\tranges = <0x0 0x0 0x0 0x40000000>;
"""
# Balanced leading/trailing context avoids patch's EOF placement rule.
tail = "\n " + """
 \t\tgpu: gpu@1800000 {
 \t\t\tcompatible = "allwinner,sun55i-a523-mali",
 \t\t\t\t     "arm,mali-valhall-jm";
 \t\t\treg = <0x1800000 0x10000>;"""
block = bus + node + tail
if not re.search(r"^\+\t\t};$", block, re.M):
    raise SystemExit("Expected one CPU CCU node in the rebased hunk")
path.write_text(patch[:start] + block + patch[end:])
HDMI_CPU_CCU_REBASE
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
    python3 - "${matches[0]}" "$target" "$prefix" <<'STRIP_FOREIGN_DTS'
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
patch = head + "".join(keep)

if sys.argv[3] == "0014":
    # The OpenWrt A523 806 patch already occupies clock ID 180 with
    # CLK_USB3_REF. Preserve that clock (used by the PCIe/USB3 combo PHY),
    # and add HDMI on ID 181. Adapt only the two conflicting upstream hunks.
    old_ccu = (
        "@@ -1539,7 +1558,7 @@ static struct clk_hw_onecell_data sun55i_a523_hw_clks = {\n"
        " \t\t[CLK_FANOUT2]\t\t= &fanout2_clk.common.hw,\n"
        " \t\t[CLK_NPU]\t\t= &npu_clk.common.hw,\n"
        " \t},\n"
        "-\t.num\t= CLK_NPU + 1,\n"
        "+\t.num\t= CLK_HDMI + 1,\n"
        " };\n"
        " \n"
        " static struct ccu_reset_map sun55i_a523_ccu_resets[] = {"
    )
    new_ccu = (
        "@@ -1539,8 +1558,8 @@ static struct clk_hw_onecell_data sun55i_a523_hw_clks = {\n"
        " \t\t[CLK_FANOUT2]\t\t= &fanout2_clk.common.hw,\n"
        " \t\t[CLK_NPU]\t\t= &npu_clk.common.hw,\n"
        " \t\t[CLK_USB3_REF]\t\t= &usb3_ref_clk.common.hw,\n"
        " \t},\n"
        "-\t.num\t= CLK_USB3_REF + 1,\n"
        "+\t.num\t= CLK_HDMI + 1,\n"
        " };\n"
        " \n"
        " static struct ccu_reset_map sun55i_a523_ccu_resets[] = {"
    )
    old_binding = (
        "@@ -186,5 +186,6 @@\n"
        " #define CLK_FANOUT1\t\t177\n"
        " #define CLK_FANOUT2\t\t178\n"
        " #define CLK_NPU\t\t\t179\n"
        "+#define CLK_HDMI\t\t180\n"
        " \n"
        " #endif /* _DT_BINDINGS_CLK_SUN55I_A523_CCU_H_ */"
    )
    new_binding = (
        "@@ -186,6 +186,7 @@\n"
        " #define CLK_FANOUT1\t\t177\n"
        " #define CLK_FANOUT2\t\t178\n"
        " #define CLK_NPU\t\t\t179\n"
        " #define CLK_USB3_REF\t\t180\n"
        "+#define CLK_HDMI\t\t181\n"
        " \n"
        " #endif /* _DT_BINDINGS_CLK_SUN55I_A523_CCU_H_ */"
    )
    if patch.count(old_ccu) != 1 or patch.count(old_binding) != 1:
        raise SystemExit("Pinned A523 HDMI clock patch 0014 changed; review rebase")
    patch = patch.replace(old_ccu, new_ccu).replace(old_binding, new_binding)
    patch = patch.replace(
        "Subject: [PATCH 014/143] clk: sunxi-ng: a523: HDMI TMDS clock at 0xb00",
        "Subject: [PATCH 014/143] clk: sunxi-ng: a523: HDMI TMDS clock at 0xb00")
    patch = patch.replace(
        "Origin: A523 display series by Justin Suess, packaged in minimyth2",
        "Rebased for OpenWrt A523 (CLK_USB3_REF=180, CLK_HDMI=181).\n"
        "Preserves OpenWrt USB3/PCIe clock and original author.\n\n"
        "Origin: A523 display series by Justin Suess, packaged in minimyth2",
        1)
    if "#define CLK_HDMI\t\t181" not in patch:
        raise SystemExit("HDMI clock ID 181 missing after rebase")
if sys.argv[3] == "0015":
    # The pinned 6.18.36 upstream patch matches an MP_DATA clock
    # declaration, but Linux 6.18.68 uses M_DATA_WITH_MUX_GATE_FEAT
    # for the A523 IOMMU clock. Keep the functional critical-clock
    # change while rebasing against the native 6.18.68 declaration.
    prefix, sep, old_diff = patch.partition(
        "diff --git a/drivers/clk/sunxi-ng/ccu-sun55i-a523.c "
    )
    if not sep or old_diff.count("@@") != 2:
        raise SystemExit("Pinned A523 IOMMU patch 0015 changed; review rebase")
    old_signature = "static SUNXI_CCU_MP_DATA_WITH_MUX_GATE_FEAT(iommu_clk"
    if old_signature not in old_diff:
        raise SystemExit("Pinned IOMMU patch 0015 has unexpected original macro")
    new_diff = """diff --git a/drivers/clk/sunxi-ng/ccu-sun55i-a523.c b/drivers/clk/sunxi-ng/ccu-sun55i-a523.c
--- a/drivers/clk/sunxi-ng/ccu-sun55i-a523.c
+++ b/drivers/clk/sunxi-ng/ccu-sun55i-a523.c
@@ -575,7 +575,12 @@ static const struct clk_parent_data iommu_parents[] = {
+/* The display/video memory path traverses the IOMMU fabric. Keep the
+ * IOMMU functional clock alive until an IOMMU consumer owns it. */
 static SUNXI_CCU_M_DATA_WITH_MUX_GATE_FEAT(iommu_clk, "iommu", iommu_parents,
 \t\t\t\t\t   0x7b0,
 \t\t\t\t\t   0, 5,\t/* M */
 \t\t\t\t\t   24, 3,\t/* mux */
 \t\t\t\t\t   BIT(31),\t/* gate */
-\t\t\t\t\t   CLK_SET_RATE_PARENT,
+\t\t\t\t\t   CLK_SET_RATE_PARENT | CLK_IS_CRITICAL,
 \t\t\t\t\t   CCU_FEATURE_UPDATE_BIT);
"""
    # Keep one original author's header and ensure exact expected hunk size.
    # Three lines of comment are inserted; hunk header includes that delta.
    new_diff = new_diff.replace("@@ -575,7 +575,12 @@", "@@ -575,7 +575,9 @@")
    patch = prefix + sep + new_diff[len("diff --git a/drivers/clk/sunxi-ng/ccu-sun55i-a523.c "):]
    patch = patch.replace(
        "Origin: A523 display series by Justin Suess, packaged in minimyth2",
        "Rebased IOMMU critical clock for A523 Linux 6.18.68 M_DATA macro.\n\n"
        "Origin: A523 display series by Justin Suess, packaged in minimyth2",
        1)
    if "CLK_SET_RATE_PARENT | CLK_IS_CRITICAL" not in patch:
        raise SystemExit("A523 IOMMU critical clock missing after rebase")
Path(sys.argv[2]).write_text(patch)
STRIP_FOREIGN_DTS
    count=$((count + 1))
done < "$repo/config/a5e-hdmi-upstream-patches.txt"
[[ $count -ge 35 && $count -le 70 ]] || { echo "unexpected HDMI patch count $count" >&2; exit 2; }
echo "Imported $count A523 DRM display patches from pinned $upstream"
echo "NOTE: these are port candidates, not a confirmed clean application to Linux 6.18.68"
