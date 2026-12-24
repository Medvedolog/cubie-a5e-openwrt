#!/usr/bin/env bash
# Build from official pinned source; no flash or publication.
set -Eeuo pipefail
trap 'rc=$?; printf "Build command failed (line %d, exit %d)\n" "$LINENO" "$rc" >&2; exit "$rc"' ERR

upstream=91bd90fd9115100ce860df93842b7f5ec38cc122
reference=main-20261222-91bd90fd9115
repo=$(cd "$(dirname "$0")/.." && pwd)
variant=${1:-pwrseq-950}
case "$variant" in
  pwrseq-950|stock-dtb) ;;
  *) echo "expected pwrseq-950 or stock-dtb" >&2; exit 2 ;;
esac
installer=${A5E_NVME_INSTALLER:-0}
case "$installer" in
  0|1) ;;
  *) echo "A5E_NVME_INSTALLER must be 0 or 1" >&2; exit 2 ;;
esac
# Explicitly opt-in; known-good SPI/NVMe build remains unchanged by default.
hdmi=${A5E_HDMI_EXPERIMENTAL:-0}
patch_preflight_only=${A5E_PATCH_PREFLIGHT_ONLY:-0}
[[ "$patch_preflight_only" == 0 || "$patch_preflight_only" == 1 ]] || { echo "A5E_PATCH_PREFLIGHT_ONLY must be 0 or 1" >&2; exit 2; }
[[ "$patch_preflight_only" == 0 || "$hdmi" == 1 ]] || { echo "Patch-only preflight requires A5E_HDMI_EXPERIMENTAL=1" >&2; exit 2; }
case "$hdmi" in
  0|1) ;;
  *) echo "A5E_HDMI_EXPERIMENTAL must be 0 or 1" >&2; exit 2 ;;
esac
[[ "$hdmi" == 0 || "$installer" == 0 ]] || {
  echo "HDMI bring-up is SD-only; NVMe installer variant forbidden" >&2; exit 2
}
if [[ "$patch_preflight_only" == 0 ]]; then
  : "${APK_SIGN_KEY:?Existing APK_SIGN_KEY is required for this signed build}"
fi
[[ "${GITHUB_SHA:-}" =~ ^[0-9a-f]{40}$ ]]
[[ "${GITHUB_REPOSITORY:-}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]
[[ "${GITHUB_RUN_ID:-}" =~ ^[0-9]+$ && "${GITHUB_RUN_ATTEMPT:-}" =~ ^[1-9][0-9]*$ ]]
[[ "$(git -C "$repo" rev-parse HEAD)" == "$GITHUB_SHA" ]] || {
  echo "APK feed identity must match the checked-out project commit" >&2
  exit 2
}
[[ "$variant" == pwrseq-950 ]] || {
  echo "the signed GitHub build is only for the pwrseq-950 variant" >&2
  exit 2
}
feed_tag="cubie-a5e-pkgs-${GITHUB_SHA:0:12}-${GITHUB_RUN_ID}-${GITHUB_RUN_ATTEMPT}"
feed_url="https://raw.githubusercontent.com/${GITHUB_REPOSITORY}/apk-feed/${feed_tag}/packages.adb"

root=${OPENWRT_BUILD_ROOT:-"$repo/build-official-openwrt"}
artifacts=${OPENWRT_ARTIFACT_ROOT:-"$repo/build-official-a5e"}
jobs=${JOBS:-$(nproc)}
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "invalid JOBS" >&2; exit 2; }
mkdir -p "$root" "$artifacts"
root=$(cd "$root" && pwd)
artifacts=$(cd "$artifacts" && pwd)
src="$root/src"
logs="$root/logs"
out="$artifacts/$variant"
if [[ -e "$src" || -e "$out" || -e "$artifacts/signed-feed" || -e "$artifacts/imagebuilder" ]]; then
  echo "refusing overwrite; choose empty build/artifact directories" >&2
  exit 2
fi
mkdir -p "$logs"
test -f "$repo/package/kernel/aic8800/patches/090-sdio-respect-mmc-clock.patch"
test -n "$(find "$repo/package/kernel/aic8800/patches" -name '100-*' -print -quit)"

git init -q "$src"
git -C "$src" remote add origin https://github.com/openwrt/openwrt.git
git -C "$src" fetch --no-tags --depth 1 origin "$upstream"
git -C "$src" checkout -q --detach FETCH_HEAD
test "$(git -C "$src" rev-parse HEAD)" = "$upstream"
# Cache immutable source archives, never modified source trees or kernels.
# OpenWrt checks the recorded hashes of fetched archives.
if [[ -n "${OPENWRT_DL_CACHE:-}" ]]; then
  mkdir -p "$OPENWRT_DL_CACHE"
  cache_dir=$(cd "$OPENWRT_DL_CACHE" && pwd)
  test ! -e "$src/dl" && test ! -L "$src/dl"
  ln -s "$cache_dir" "$src/dl"
fi
cd "$src"
# U-Boot v2026.10 upstream has neither sun55i PCIe/ComboPHY DT nodes
# nor the corresponding controller/PHY drivers. Armbian's board patch 01
# references &pcie and &combophy, so install its complete common stack
# before the board-specific 01-05 patches. All sources are vendored from
# Armbian/build 2bf2bfa84162f2f388570a29266877eac49e4041 and versioned in this repository.
bootpatchdir=package/boot/uboot-sunxi/patches
mkdir -p "$bootpatchdir"
common_dir="$repo/patches/armbian/u-boot-v2026.10-a5e/common"
for entry in \
  10-clk-sunxi-add-sun55i-a523-pcie-usb3-clocks.patch \
  11-arm64-dts-allwinner-sun55i-a523-add-pcie-spi-combophy.patch \
  12-phy-allwinner-add-pcie-usb3-driver.patch \
  13-pcie-sunxi-add-dw-pcie-support-for-sun55i.patch \
  14-pcie-sunxi-link-timing-after-perst.patch \
  15-pcie-sunxi-fix-config-cycles-behind-switch.patch \
  16-sunxi-add-nvme-boot-target.patch \
  17-sunxi-nvme-boot-target-before-network.patch; do
  name="${entry#??-}"
  source_patch="$common_dir/$name"
  target_patch="$bootpatchdir/97-$entry"
  test -s "$source_patch" && test ! -e "$target_patch"
  cp "$source_patch" "$target_patch"
done
for name in 01-arm64-dts-sun55i-a527-cubie-a5e-enable-spi0-pcie-combophy.patch 02-edit-radxa-cubie-a5e-defconfig.patch 03-sunxi-dram-a523-alternative-parameters.patch 04-sunxi-dram-a523-validate-memory.patch 05-sunxi-dram-a523-cubie-a5e-2gb-tpr.patch; do
  source_patch="$repo/patches/armbian/u-boot-v2026.10-a5e/$name"
  target_patch="$bootpatchdir/98-$name"
  test -s "$source_patch" && test ! -e "$target_patch"
  cp "$source_patch" "$target_patch"
done
if [[ "$patch_preflight_only" == 0 ]]; then
  (umask 077; printf '%s\n' "$APK_SIGN_KEY" >private-key.pem)
  unset APK_SIGN_KEY
  trap 'rm -f "$src/private-key.pem"' EXIT
  # Build host never writes the private project key to logs or artifacts.
  openssl ec -in private-key.pem -check -noout >/dev/null 2>&1
  openssl ec -in private-key.pem -pubout >public-key.pem 2>/dev/null
  openssl ec -pubin -in public-key.pem -text -noout | grep -Eq 'ASN1 OID: prime256v1$'
fi
# Override the generator used by both base-files and the non-standalone
# ImageBuilder so neither can silently pull kmods from a rolling Snapshot.
python3 - "$feed_url" "$installer" "$repo/config/modem-packages.txt" "$repo/config/diagnostic-packages.txt" <<'OPENWRT_PATCH'
from pathlib import Path
import re
import sys

feeds = Path("include/feeds.mk")
source = feeds.read_text()
def new_repo(_):
    return ("define FeedSourcesAppendAPK\n"
            "( echo '" + sys.argv[1] + "' ) >> $(1)\nendef")
source, n = re.subn(r"^define FeedSourcesAppendAPK\n.*?^endef$", new_repo,
                    source, flags=re.M | re.S)
if n != 1:
    raise SystemExit("Upstream APK feed generator changed")
feeds.write_text(source)
profile = Path("target/linux/sunxi/image/cortexa53.mk")
source = profile.read_text()
modem_packages = " ".join(
    line.strip() for line in Path(sys.argv[3]).read_text().splitlines()
    if line.strip() and not line.lstrip().startswith("#")
)
if not modem_packages:
    raise SystemExit("A5E modem package manifest is empty")
diag_packages = " ".join(
    line.strip() for line in Path(sys.argv[4]).read_text().splitlines()
    if line.strip() and not line.lstrip().startswith("#")
)
if not diag_packages:
    raise SystemExit("A5E diagnostic package manifest is empty")

def add_profile_packages(match):
    installer_extra = " a5e-nvme-installer" if sys.argv[2] == "1" else ""
    return (match[1]
            + "  DEVICE_PACKAGES += kmod-aic8800-sdio aic8800-sdio-firmware "
            + "wpad-mbedtls -wpad-basic-mbedtls aic8800-recovery "
            + "luci luci-theme-footstrap luci-theme-bootstrap luci-app-a5e-board "
            + modem_packages + " " + diag_packages + installer_extra + "\n"
            + match[2])
source, n = re.subn(r"(^define Device/radxa_cubie-a5e\n.*?)(^endef$)", add_profile_packages,
                    source, flags=re.M | re.S)
if n != 1:
    raise SystemExit("Upstream Cubie A5E profile changed")
profile.write_text(source)
if sys.argv[2] == "1":
    # Do not select BUSYBOX_CUSTOM, change only this one pinned
    # default so the remaining stock OpenWrt applets stay unchanged.
    busybox = Path("package/utils/busybox/Config-defaults.in")
    source = busybox.read_text()
    old = "config BUSYBOX_DEFAULT_FLASHCP\n\tbool\n\tdefault n\n"
    if source.count(old) != 1:
        raise SystemExit("Upstream BusyBox flashcp default changed")
    busybox.write_text(source.replace(old, old.replace("default n", "default y")))
OPENWRT_PATCH
test ! -e package/kernel/aic8800
cp -a "$repo/package/kernel/aic8800" package/kernel/
# Package the existing manual tool so same-build ImageBuilder includes it
# too. Do not carry over old test overlays or anything that runs on boot.
recovery=package/utils/aic8800-recovery
test ! -e "$recovery"
cp -a "$repo/$recovery" "$recovery"
mkdir "$recovery/files"
cp "$repo/files/lib/aic8800.sh" "$recovery/files/"
python3 - "$repo/files/usr/sbin/aic8800-recover" "$recovery/files/aic8800-recover" <<'RECOVERY_PATCH'
from pathlib import Path
import sys

source = Path(sys.argv[1]).read_text()
# This build deliberately has no legacy first-boot test defaults. Remove
# the dormant branch too, so recovery never executes a stale copy.
begin = "# Only if first-boot defaults are still pending:"
end = '/sbin/wifi config || fail "wifi config failed"'
if source.count(begin) != 1 or source.count(end) != 1:
    raise SystemExit("Unexpected AIC8800 recovery source; re-review the legacy defaults block")
start, stop = source.index(begin), source.index(end)
if stop <= start or "99-cubie-a5e-test-config" not in source[start:stop]:
    raise SystemExit("Unexpected AIC8800 recovery defaults block")
Path(sys.argv[2]).write_text(source[:start] + source[stop:])
RECOVERY_PATCH
sh -n "$recovery/files/aic8800-recover"
sh -n "$recovery/files/aic8800.sh"
board_ui=package/luci/luci-app-a5e-board
test ! -e "$board_ui"
mkdir -p "$(dirname "$board_ui")"
cp -a "$repo/$board_ui" "$board_ui"
# Preserve executable rpcd discovery even if the repository write path
# materialized source files without executable bits.
board_rpc="$board_ui/root/usr/libexec/rpcd/luci.a5e-board"
chmod 0755 "$board_rpc"
sh -n "$board_rpc"
wwan_defaults=files/etc/uci-defaults/zz-a5e-wwan-wan-zone
if [[ "$hdmi" == 1 ]]; then
  # The ImageBuilder reuses signed base-files, not the source tree's
  # files/ overlay. Keep the WWAN default in both kinds of SD image.
  wwan_dest="package/base-files/$wwan_defaults"
else
  wwan_dest="$wwan_defaults"
fi
mkdir -p "$(dirname "$wwan_dest")"
install -m 0755 "$repo/$wwan_defaults" "$wwan_dest"
if [[ "$variant" == pwrseq-950 ]]; then
  patch_dir=target/linux/sunxi/patches-6.18
  test -f "$patch_dir/701-Add-wifi-mmc1-to-Radxa-Cubie-A5E.patch"
  for patch_name in 950-arm64-dts-allwinner-a527-cubie-a5e-wifi-pwrseq.patch \
                    952-arm64-dts-cubie-a5e-bldo1-always-on.patch; do
    test -s "$repo/$patch_dir/$patch_name"
    test ! -e "$patch_dir/$patch_name"
    cp "$repo/$patch_dir/$patch_name" "$patch_dir/"
  done
  dvfs_dir="$repo/patches/armbian/linux-6.18-a5e-cpufreq"
  while IFS=: read -r patch_name source_name; do
    test -s "$dvfs_dir/$source_name"
    test ! -e "$patch_dir/$patch_name"
    cp "$dvfs_dir/$source_name" "$patch_dir/$patch_name"
  done <<'A5E_CPU_DVFS_PATCHES'
820-sun55i-a523-cpu-ccu-01-update-bits.patch:01-cpu-ccu-update-bits.patch
821-sun55i-a523-cpu-ccu-02-dt-bindings.patch:02-cpu-ccu-dt-bindings.patch
822-sun55i-a523-cpu-ccu-03-driver.patch:03-cpu-ccu-driver.patch
823-sun55i-a523-cpu-ccu-04-dtsi-clocks.patch:04-cpu-ccu-dtsi-clocks.patch
824-sun55i-a523-speedbin-01-opp-binding.patch:05-speedbin-opp-binding.patch
825-sun55i-a523-speedbin-02-cpufreq-blocklist.patch:06-speedbin-cpufreq-blocklist.patch
826-sun55i-a523-speedbin-03-cpufreq-nvmem.patch:07-speedbin-cpufreq-nvmem.patch
827-sun55i-a523-speedbin-04-opp-tables.patch:08-speedbin-opp-tables.patch
828-sun55i-a527-cubie-a5e-05-enable-cpufreq.patch:09-cubie-a5e-enable-cpufreq.patch
829-sun55i-a527-cubie-a5e-thermal-backstop.patch:10-cubie-a5e-thermal-backstop.patch
A5E_CPU_DVFS_PATCHES
  kernel_fragment=target/linux/sunxi/cortexa53/config-6.18
  test -s "$kernel_fragment"
  sed -i '/^# CONFIG_SUN55I_A523_CPU_CCU is not set$/d; /^CONFIG_SUN55I_A523_CPU_CCU=/d; /^# CONFIG_CPU_FREQ_GOV_SCHEDUTIL is not set$/d; /^CONFIG_CPU_FREQ_GOV_SCHEDUTIL=/d' "$kernel_fragment"
  printf '\nCONFIG_SUN55I_A523_CPU_CCU=y\nCONFIG_CPU_FREQ_GOV_SCHEDUTIL=y\n' >> "$kernel_fragment"
  grep -Fxq CONFIG_SUN55I_A523_CPU_CCU=y "$kernel_fragment"
  grep -Fxq CONFIG_CPU_FREQ_GOV_SCHEDUTIL=y "$kernel_fragment"
fi
if [[ "$hdmi" == 1 ]]; then
  # Candidate A523 DRM/HDMI source patch series. Isolated to SD test variant.
  bash "$repo/scripts/import-a5e-hdmi-patches.sh" "$patch_dir"
  test -s "$repo/patches/a5e-hdmi/940-arm64-dts-a527-cubie-a5e-hdmi-drm.patch"
  test ! -e "$patch_dir/940-arm64-dts-a527-cubie-a5e-hdmi-drm.patch"
  cp "$repo/patches/a5e-hdmi/940-arm64-dts-a527-cubie-a5e-hdmi-drm.patch" "$patch_dir/940-arm64-dts-a527-cubie-a5e-hdmi-drm.patch"
  python3 - "$kernel_fragment" "$repo/config/a5e-hdmi-kconfig.txt" <<'HDMI_KCONFIG'
from pathlib import Path
import re
import sys
kernel = Path(sys.argv[1])
config = Path(sys.argv[2])
want = [line.strip() for line in config.read_text().splitlines()
        if re.fullmatch(r"(?:# )?CONFIG_[A-Z0-9_]+(?:=[^ ]+| is not set)", line.strip())]
names = {re.match(r"(?:# )?(CONFIG_[A-Z0-9_]+)", line).group(1)
         for line in want}
assert len(names) == len(want), "HDMI Kconfig fragment has duplicate symbols"
assert "# CONFIG_UCLAMP_TASK is not set" in want
old = kernel.read_text().splitlines()
old = [line for line in old if not any(
    re.fullmatch(r"(?:# )?" + re.escape(name) + r"(?:=.*| is not set)", line)
    for name in names)]
kernel.write_text("\n".join(old) + "\n\n# Cubie A5E HDMI console experiment\n"
                  + "\n".join(want) + "\n")
HDMI_KCONFIG
  grep -Fxq '# CONFIG_UCLAMP_TASK is not set' "$kernel_fragment" || {
    echo '::error::UCLAMP_TASK must be explicitly disabled for HDMI schedutil kernel' >&2
    exit 2
  }
  inittab=package/base-files/files/etc/inittab
  grep -Fqx '::askconsole:/usr/libexec/login.sh' "$inittab"
  ! grep -Fq 'tty1::askfirst:' "$inittab"
  printf '%s\n' 'tty1::askfirst:/usr/libexec/login.sh' >>"$inittab"
  # Separate diagnostic virtual terminal (Alt-F12) for the full syslog.
  printf '%s\n' 'tty12::respawn:/sbin/logread -f' >>"$inittab"
fi
if [[ "$patch_preflight_only" == 1 ]]; then
  # Cheap isolated CI stage: exact OpenWrt commit, full kernel patch series,
  # no feeds, APK packages, cross-toolchain or firmware build.
  cat > .config <<'A5E_PATCH_CONFIG'
CONFIG_TARGET_sunxi=y
CONFIG_TARGET_sunxi_cortexa53=y
CONFIG_TARGET_sunxi_cortexa53_DEVICE_radxa_cubie-a5e=y
A5E_PATCH_CONFIG
  make defconfig >"$logs/patch-defconfig.log" 2>&1 || {
    tail -n 100 "$logs/patch-defconfig.log" >&2
    exit 1
  }
  grep -Fxq CONFIG_TARGET_sunxi_cortexa53_DEVICE_radxa_cubie-a5e=y .config
  echo '::group::A527 Linux source download (no package universe)'
  if ! make -j1 target/linux/download V=s >"$logs/kernel-source-download.log" 2>&1; then
    echo '::endgroup::'
    echo '::error::A527 kernel source download failed'
    tail -n 100 "$logs/kernel-source-download.log" >&2
    exit 1
  fi
  echo '::endgroup::'
  echo '::group::A527 full source patch preflight (no package compilation)'
  if ! make -j1 target/linux/prepare V=s >"$logs/kernel-patch-prepare.log" 2>&1; then
    echo '::endgroup::'
    echo '::error::A527 kernel patches did not prepare: see kernel-patch-prepare.log'
    grep -En 'Hunk #[0-9]+ FAILED|Patch failed!|malformed patch|error:|Error [0-9]+' "$logs/kernel-patch-prepare.log" | tail -n 40 >&2 || true
    tail -n 100 "$logs/kernel-patch-prepare.log" >&2
    exit 1
  fi
  kernel_dir="$src/build_dir/target-aarch64_cortex-a53_musl/linux-sunxi_cortexa53/linux-6.18.68"
  board_dts="$kernel_dir/arch/arm64/boot/dts/allwinner/sun55i-a527-cubie-a5e.dts"
  test -s "$board_dts"
  test -s "$kernel_dir/drivers/gpu/drm/sun4i/sun55i_de.c"
  for needle in 'cpu0_hot95: cpu-trip-3' 'cpu0_hot100: cpu-trip-4' \
      'cpu4_hot95: cpu-trip-3' 'cpu4_hot100: cpu-trip-4' \
      'hdmi-connector' 'a5e_cma_low: linux,cma' 'a5e_hdmi_out_con: endpoint'; do
    grep -Fq "$needle" "$board_dts" || {
      echo "::error::Missing required prepared DTS marker: $needle" >&2
      exit 1
    }
  done
  echo '::endgroup::'
  echo '::group::Compile patched A523-based DTBs with host tools'
  # The full target compiles both of these boards from the shared A523 DTSI.
  # Catch phandle/duplicate-label errors before building the cross-compiler.
  dts_dir="$kernel_dir/arch/arm64/boot/dts/allwinner"
  if ! (
    for board in sun55i-a527-cubie-a5e sun55i-h728-x96qpro+; do
      printf 'Checking %s\n' "$board"
      gcc -E -nostdinc -undef -D__DTS__ -x assembler-with-cpp \
        -I "$kernel_dir/scripts/dtc/include-prefixes" \
        "$dts_dir/$board.dts" -o "$logs/$board.dts.preprocessed" || exit 1
      dtc -E iommus_property -I dts -O dtb -i "$dts_dir" \
        -o "$logs/$board.dtb" "$logs/$board.dts.preprocessed" || exit 1
      test "$(fdtget -t u "$logs/$board.dtb" /soc/iommu@2010000 '#iommu-cells')" = 1 || exit 1
      root_nodes=$(fdtget -l "$logs/$board.dtb" /) || exit 1
      if grep -Fxq 'iommu@2010000' <<<"$root_nodes"; then
        echo 'Unexpected vendor IOMMU node at the root of the device tree' >&2
        exit 1
      fi
    done
    # Reuse the packaged-image DVFS and thermal verification on the hot path.
    # A syntactically valid DTB can still put a provider on the wrong bus.
    python3 - "$repo/scripts/check-official-aic8800.py" "$logs/sun55i-a527-cubie-a5e.dtb" <<'A5E_DTB_CONTRACT' || exit 1
import runpy
import sys

runpy.run_path(sys.argv[1])["verify_cpufreq"](sys.argv[2])
A5E_DTB_CONTRACT
    test "$(fdtget -t s "$logs/sun55i-a527-cubie-a5e.dtb" /soc/hdmi@5520000 status)" = okay || exit 1
    test "$(fdtget -t s "$logs/sun55i-a527-cubie-a5e.dtb" /display-engine status)" = okay || exit 1
    fdtget -l "$logs/sun55i-a527-cubie-a5e.dtb" /hdmi-connector || exit 1
  ) >"$logs/hdmi-dtb-preflight.log" 2>&1; then
    echo '::endgroup::'
    echo '::error::Patched A523 DTB preflight failed'
    cat "$logs/hdmi-dtb-preflight.log" >&2
    exit 1
  fi
  echo '::endgroup::'
  echo 'A523 DTB preflight PASS (Cubie A5E and H728 X96Q Pro+).'
  echo '::group::A527 Kconfig audit BEFORE toolchain or firmware packages'
  if ! bash "$repo/scripts/check-a5e-hdmi-kconfig.sh" "$src" "$logs" fast \
      >"$logs/kconfig-fast-run.log" 2>&1; then
    echo '::endgroup::'
    echo '::error::Unanswered Linux Kconfig symbols: refusing expensive toolchain/image build'
    cat "$logs/kconfig-fast-run.log" >&2
    exit 1
  fi
  echo '::endgroup::'
  echo 'A527 HDMI patch + fast Kconfig preflight PASS. CPU DVFS, 95/100 C thermal, DRM/HDMI source and board DTS retained.'
  if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    printf '%s\n' '## Cubie A5E HDMI kernel patch preflight: PASS' \
      '- Full pinned OpenWrt kernel patch series applied cleanly (Linux 6.18.68).' \
      '- A527 CPU DVFS and 95/100 C thermal backstop retained.' \
      '- A523 DRM/HDMI source and both patched board DTBs verified.' \
      '- This does not establish compilation, boot, HDMI output or modem function.' >>"$GITHUB_STEP_SUMMARY"
  fi
  exit 0
fi
if [[ "$installer" == 1 ]]; then
  installer_pkg=package/utils/a5e-nvme-installer
  test ! -e "$installer_pkg"
  cp -a "$repo/$installer_pkg" "$installer_pkg"
  mkdir "$installer_pkg/files"
  install -m 0755 "$repo/files/usr/sbin/a5e-install-nvme" "$installer_pkg/files/a5e-install-nvme"
  install -m 0755 "$repo/files/usr/sbin/a5e-flash-spi-nvme" "$installer_pkg/files/a5e-flash-spi-nvme"
  install -m 0755 "$repo/files/etc/init.d/a5e-bootlog" "$installer_pkg/files/a5e-bootlog"
  sh -n "$installer_pkg/files/a5e-install-nvme"
  sh -n "$installer_pkg/files/a5e-flash-spi-nvme"

  kernel_patch="$repo/patches/openwrt/0004-cubie-a5e-installer-nvme-spi-builtins.patch"
  git apply --check "$kernel_patch"
  git apply "$kernel_patch"
  patch_name=951-arm64-dts-a5e-spi-nor-installer.patch
  test -f "$patch_dir/019-02-v6.19-spi-sun6i-Support-A523-s-SPI-controllers.patch"
  test -f "$patch_dir/804-arm64-dts-allwinner-a527-cubie-a5e-enable-PCIe-USB-C.patch"
  test ! -e "$patch_dir/$patch_name"
  cp "$repo/$patch_dir/$patch_name" "$patch_dir/"
fi
# Reproducible, source-level APK proxy fix. Keep the official uclient
# source version and ABI; bump only package releases. Both source patches
# are from pinned PR #29, rebased for the exact official snapshot.
uclient_make=package/libs/uclient/Makefile
grep -Fxq 'PKG_SOURCE_VERSION:=33d346a888bd55b785b55722373b8ba1708e74f2' "$uclient_make"
grep -Fxq 'PKG_RELEASE=2' "$uclient_make"
sed -i 's/^PKG_RELEASE=2$/PKG_RELEASE=3/' "$uclient_make"
uclient_patch_dir=package/libs/uclient/patches
mkdir -p "$uclient_patch_dir"
test ! -e "$uclient_patch_dir/100-proxy-env-and-https-connect.patch"
cp "$repo/patches/openwrt/uclient/100-proxy-env-and-https-connect.patch" "$uclient_patch_dir/"
apk_make=package/system/apk/Makefile
grep -Fxq 'PKG_SOURCE_VERSION:=ad83904cb7ce27acf3e132846026e6d148f32727' "$apk_make"
grep -Fxq 'PKG_RELEASE:=1' "$apk_make"
sed -i 's/^PKG_RELEASE:=1$/PKG_RELEASE:=2/' "$apk_make"
test -s package/system/apk/patches/0101-io-add-support-for-libuclient-io_url.patch
test ! -e package/system/apk/patches/0102-libuclient-env-proxy.patch
cp "$repo/patches/openwrt/apk/0102-libuclient-env-proxy.patch" package/system/apk/patches/

# Exact official feeds.buildinfo (downloaded and verified on 2026-11-23).
cp "$repo/config/feeds.official-r38527.conf" feeds.conf
{
  ./scripts/feeds update -a
  ./scripts/feeds install -a
  ./scripts/feeds list -fs
} 2>&1 | tee "$logs/feeds.log"
while read -r kind feed location; do
  [[ "$kind" == src-git && "$location" == *^* ]] || exit 2
  test "$(git -C "feeds/$feed" rev-parse HEAD)" = "${location##*^}"
done < feeds.conf

# The pinned official LuCI feed ships both themes. Its package scripts
# register them, but deliberately leave the existing mediaurlbase alone.
# Set the fresh-install conffile in luci-base so the firmware AND same-build
# ImageBuilder use Footstrap without overwriting an admin's UCI selection.
luci_revision=$(git -C feeds/luci rev-parse HEAD)
luci_theme=feeds/luci/themes/luci-theme-footstrap/Makefile
test -f "$luci_theme" || { echo "Footstrap not present in pinned LuCI $luci_revision" >&2; exit 2; }
python3 - <<'LUCI_PATCH' | tee "$logs/luci-default-theme.log"
from pathlib import Path

config = Path("feeds/luci/modules/luci-base/root/etc/config/luci")
original = config.read_text()
old = "\toption mediaurlbase '/luci-static/bootstrap'\n"
if original.count(old) != 1:
    raise SystemExit("unexpected LuCI stock default theme config at pinned feed")
config.write_text(original.replace(old, "\toption mediaurlbase '/luci-static/footstrap'\n", 1))
print("LuCI fresh-install theme: Footstrap (Bootstrap retained)")
LUCI_PATCH
printf 'luci_upstream_commit=%s\n' "$luci_revision" | tee -a "$logs/luci-default-theme.log"
git -C feeds/luci diff -- modules/luci-base/root/etc/config/luci | tee -a "$logs/luci-default-theme.log"

cp "$repo/config/diffconfig.official-aic8800" .config
if [[ "$installer" == 1 ]]; then
  # Replace, not duplicate, the common partition size in the config seed.
  grep -Fx CONFIG_TARGET_ROOTFS_PARTSIZE=512 .config
  sed -i '/^CONFIG_TARGET_ROOTFS_PARTSIZE=/d' .config
  cat "$repo/config/diffconfig.official-a5e-nvme-installer" >>.config
fi
make defconfig 2>&1 | tee "$logs/defconfig.log"
if [[ "$hdmi" == 1 ]]; then
  grep -Fx 'tty1::askfirst:/usr/libexec/login.sh' package/base-files/files/etc/inittab
  grep -Fx 'tty12::respawn:/sbin/logread -f' package/base-files/files/etc/inittab
  test -s target/linux/sunxi/patches-6.18/940-arm64-dts-a527-cubie-a5e-hdmi-drm.patch
  printf 'A5E HDMI: staged DRM driver series, Cubie DT graph and tty1 getty\n'
fi
for setting in \
    CONFIG_TARGET_sunxi_cortexa53_DEVICE_radxa_cubie-a5e=y \
    CONFIG_TARGET_ROOTFS_EXT4FS=y CONFIG_TARGET_ROOTFS_SQUASHFS=y \
    CONFIG_IB=y CONFIG_USE_APK=y CONFIG_SIGNED_PACKAGES=y CONFIG_SIGNATURE_CHECK=y CONFIG_SIGN_EACH_PACKAGE=y \
    CONFIG_PACKAGE_luci=y CONFIG_PACKAGE_luci-base=y CONFIG_PACKAGE_uhttpd=y \
    CONFIG_PACKAGE_luci-theme-footstrap=y CONFIG_PACKAGE_luci-theme-bootstrap=y CONFIG_PACKAGE_luci-app-a5e-board=y \
    CONFIG_PACKAGE_kmod-usb-net-qmi-wwan=y \
    CONFIG_PACKAGE_kmod-usb-net-cdc-mbim=y CONFIG_PACKAGE_kmod-usb-serial-option=y CONFIG_PACKAGE_kmod-usb-acm=y \
    CONFIG_PACKAGE_kmod-aic8800-sdio=y CONFIG_PACKAGE_aic8800-sdio-firmware=y CONFIG_PACKAGE_aic8800-recovery=y \
    CONFIG_PACKAGE_wpad-mbedtls=y; do
  grep -Fx "$setting" .config
done
grep -Fx '# CONFIG_IB_STANDALONE is not set' .config
# Required userland must be built and packaged, never merely suggested.
while IFS= read -r pkg; do
  [[ -n "$pkg" && "$pkg" != \#* ]] || continue
  grep -Fx "CONFIG_PACKAGE_${pkg}=y" .config || {
    echo "Missing required diagnostic package: $pkg" >&2
    exit 2
  }
done <"$repo/config/diagnostic-packages.txt"
grep -Fx CONFIG_PACKAGE_libuclient=y .config
if [[ "$installer" == 1 ]]; then
  for setting in CONFIG_TARGET_ROOTFS_PARTSIZE=2048 \
      CONFIG_PACKAGE_a5e-nvme-installer=y CONFIG_PACKAGE_parted=y \
      CONFIG_PACKAGE_e2fsprogs=y CONFIG_PACKAGE_resize2fs=y \
      '# CONFIG_BUSYBOX_CUSTOM is not set' \
      CONFIG_BUSYBOX_DEFAULT_CMP=y CONFIG_BUSYBOX_DEFAULT_DD=y \
      CONFIG_BUSYBOX_DEFAULT_FEATURE_DD_IBS_OBS=y CONFIG_BUSYBOX_DEFAULT_GZIP=y \
      CONFIG_BUSYBOX_DEFAULT_FEATURE_GZIP_DECOMPRESS=y CONFIG_BUSYBOX_DEFAULT_FLASHCP=y \
      CONFIG_BUSYBOX_DEFAULT_HEAD=y CONFIG_BUSYBOX_DEFAULT_FEATURE_FANCY_HEAD=y \
      CONFIG_BUSYBOX_DEFAULT_MKTEMP=y CONFIG_BUSYBOX_DEFAULT_READLINK=y \
      CONFIG_BUSYBOX_DEFAULT_FEATURE_READLINK_FOLLOW=y CONFIG_BUSYBOX_DEFAULT_SHA256SUM=y; do
    grep -Fx "$setting" .config
  done
else
  grep -Fx CONFIG_TARGET_ROOTFS_PARTSIZE=512 .config
fi
if grep -Fxq CONFIG_AIC8800_SDIO_BT_SUPPORT=y .config; then
  echo "refusing untested SDIO Bluetooth configuration" >&2
  exit 2
fi
# Fail fast on *every* kernel patch before U-Boot/toolchain/world compilation.
# OpenWrt target/linux/prepare applies the ordered full patch series:
# A523 CPU/DVFS/thermal, HDMI DRM, IOMMU, Cubie DTS and Wi-Fi.
if [[ "$hdmi" == 1 ]]; then
  echo '::group::A527 full kernel patch preflight: make target/linux/prepare'
  if ! make -j1 target/linux/prepare V=s >"$logs/kernel-patch-prepare.log" 2>&1; then
    echo '::endgroup::'
    echo '::error::Kernel patch preflight failed. Skipping entire firmware build.'
    grep -En 'Hunk #[0-9]+ FAILED|Patch failed!|malformed patch|error:|Error [0-9]+' "$logs/kernel-patch-prepare.log" | tail -n 40 >&2 || true
    tail -n 120 "$logs/kernel-patch-prepare.log" >&2
    exit 1
  fi
  kernel_src="$src/build_dir/target-aarch64_cortex-a53_musl/linux-sunxi_cortexa53/linux-6.18.68"
  board_dts="$kernel_src/arch/arm64/boot/dts/allwinner/sun55i-a527-cubie-a5e.dts"
  test -s "$board_dts"
  for needle in 'cpu0_hot95: cpu-trip-3' 'cpu0_hot100: cpu-trip-4' \
      'cpu4_hot95: cpu-trip-3' 'cpu4_hot100: cpu-trip-4' \
      'hdmi-connector' 'a5e_cma_low: linux,cma' 'a5e_hdmi_out_con: endpoint'; do
    grep -Fq "$needle" "$board_dts" || {
      echo "::error::Missing required DTS thermal/HDMI source marker: $needle"
      exit 1
    }
  done
  test -s "$kernel_src/drivers/gpu/drm/sun4i/sun55i_de.c" || {
    echo '::error::A523 native DE/RCQ backend missing after patch preflight'
    exit 1
  }
  echo '::endgroup::'
  echo 'A527 full patch preflight PASS; CPU thermal 95/100 C protections retained, HDMI DRM source/DT present.'
  echo '::group::A527 full Kconfig audit with final OpenWrt package overrides'
  if ! bash "$repo/scripts/check-a5e-hdmi-kconfig.sh" "$src" "$logs" full \
      >"$logs/kconfig-full-run.log" 2>&1; then
    echo '::endgroup::'
    echo '::error::Unanswered Linux Kconfig symbols in FINAL package configuration'
    cat "$logs/kconfig-full-run.log" >&2
    exit 1
  fi
  echo '::endgroup::'
  # Only after the audit passes may the expensive toolchain/build begin.
fi
# OpenWrt's source mirror has no vendor archive. Git/Zstd repacking is
# not byte-identical to the package pin. Seed only the original archive.
aic_tar='aic8800-2026.03.10~89f865b8.tar.zst'
aic_sha='fb54d2ac13109cf49c1b981424f26e3cc595826f033392284f6b3835a162e069'
grep -Fxq "PKG_MIRROR_HASH:=$aic_sha" package/kernel/aic8800/Makefile
mkdir -p dl
if ! printf '%s  %s\n' "$aic_sha" "dl/$aic_tar" | sha256sum --check --status -; then
  (
    aic_tmp=$(mktemp "dl/.aic8800.XXXXXX")
    trap 'rm -f -- "$aic_tmp"' EXIT
    curl --fail --location --silent --show-error --retry 3 --retry-all-errors \
      --connect-timeout 15 --max-time 120 -o "$aic_tmp" "https://sources.immortalwrt.org/$aic_tar"
    printf '%s  %s\n' "$aic_sha" "$aic_tmp" | sha256sum --check -
    mv -f -- "$aic_tmp" "dl/$aic_tar"
  )
fi
printf '%s  %s\n' "$aic_sha" "dl/$aic_tar" | sha256sum --check -
make -j"$jobs" download V=s 2>&1 | tee "$logs/download.log"
# The direct package/boot/uboot-sunxi/compile target bypasses OpenWrt
# world/prepare and hence does not prepare staging_dir/host/bin/sed.
# The U-Boot host dependencies (notably Lua) require that staged tool.
# Prepare official host tools first; fail early and preserve the log.
if [[ "$installer" == 1 ]]; then
  if ! make -j"$jobs" tools/compile V=s >"$logs/host-tools.log" 2>&1; then
    tail -n 100 "$logs/host-tools.log" >&2
    exit 1
  fi
  test -x "$src/staging_dir/host/bin/sed" || {
    echo "Missing OpenWrt host sed after tools/compile" >&2
    exit 1
  }
  # A direct U-Boot package target can compile package/libs/toolchain before
  # libgcc_s.so is staged. Complete the cross-compiler first. The ordinary
  # world target already does this, but the explicit U-Boot prebuild did not.
  if ! make -j"$jobs" toolchain/compile V=s >"$logs/toolchain.log" 2>&1; then
    tail -n 100 "$logs/toolchain.log" >&2
    exit 1
  fi
  if ! compgen -G "$src/staging_dir/toolchain-*/lib/libgcc_s.so.*" >/dev/null; then
    echo "Missing staged target libgcc_s.so after toolchain/compile" >&2
    exit 1
  fi
  # Build and pin the same-run Armbian-patched A5E U-Boot.
  if ! make -j"$jobs" package/boot/uboot-sunxi/compile V=s >"$logs/uboot-a5e.log" 2>&1; then
    tail -n 100 "$logs/uboot-a5e.log" >&2
    exit 1
  fi
  mapfile -d '' -t uboot_candidates < <(find "$src/build_dir" -type f -path '*/u-boot-radxa-cubie-a5e/*/u-boot-sunxi-with-spl.bin' -print0)
  if [[ "${#uboot_candidates[@]}" != 1 ]]; then
    echo "Expected exactly one Armbian-patched A5E U-Boot, found ${#uboot_candidates[@]}" >&2
    find "$src/build_dir" -name u-boot-sunxi-with-spl.bin -print >&2
    exit 2
  fi
  donor="$artifacts/armbian-boot"
  mkdir -p "$donor"
  install -m 0644 "${uboot_candidates[0]}" "$donor/armbian-u-boot-sunxi-with-spl.bin"
  python3 - "$donor/armbian-u-boot-sunxi-with-spl.bin" "$installer_pkg/files/a5e-install-nvme" "$installer_pkg/files/a5e-flash-spi-nvme" <<'PIN_A5E_LOADER'
import hashlib
from pathlib import Path
import re
import sys
blob = Path(sys.argv[1]).read_bytes()
assert blob[4:12] == b"eGON.BT0", "not a sunxi SPL"
assert 262144 < len(blob) < (1048576 - 8192), "SPL/U-Boot overlaps boot partition"
digest = hashlib.sha256(blob).hexdigest()
for script_path in sys.argv[2:]:
    script = Path(script_path)
    src = script.read_text()
    src, n1 = re.subn(r"^SPI_SHA=[0-9a-f]{64}$", "SPI_SHA=" + digest, src, count=1, flags=re.M)
    src, n2 = re.subn(r"^SPI_BYTES=[0-9]+$", "SPI_BYTES=" + str(len(blob)), src, count=1, flags=re.M)
    assert n1 == n2 == 1, f"{script.name}: SHA/size pins not found exactly once"
    script.write_text(src)
print("Same-run U-Boot v2026.10: bytes", len(blob), "sha256", digest)
PIN_A5E_LOADER
  sh -n "$installer_pkg/files/a5e-install-nvme"
  sh -n "$installer_pkg/files/a5e-flash-spi-nvme"
  (cd "$donor" && sha256sum armbian-u-boot-sunxi-with-spl.bin >SHA256SUMS && sha256sum -c SHA256SUMS)
fi
# Compile kernel, built-in A523 DRM/HDMI and DTB before all userland.
# Prepare host tools and target toolchain first, then fail fast if kernel fails.
if [[ "$hdmi" == 1 ]]; then
  for stage in tools toolchain; do
    if ! make -j"$jobs" "$stage/compile" V=s >"$logs/hdmi-$stage-compile.log" 2>&1; then
      echo "::error::HDMI prerequisite $stage/compile failed"
      tail -n 100 "$logs/hdmi-$stage-compile.log" >&2
      exit 1
    fi
  done
  echo '::group::Compile A523 DRM/HDMI kernel and Cubie A5E DTB'
  if ! make -j"$jobs" target/linux/compile V=s >"$logs/hdmi-kernel-compile.log" 2>&1; then
    echo '::endgroup::'
    echo '::error::HDMI kernel compilation failed; userland firmware build skipped'
    grep -En 'error:|Error [0-9]+|undefined reference|No rule to make target' "$logs/hdmi-kernel-compile.log" | tail -n 50 >&2 || true
    tail -n 120 "$logs/hdmi-kernel-compile.log" >&2
    exit 1
  fi
  kernel_dir="$src/build_dir/target-aarch64_cortex-a53_musl/linux-sunxi_cortexa53/linux-6.18.68"
  test -s "$kernel_dir/arch/arm64/boot/dts/allwinner/sun55i-a527-cubie-a5e.dtb"
  test -s "$kernel_dir/arch/arm64/boot/Image"
  bash "$repo/scripts/check-a5e-hdmi-kconfig.sh" --require-builtins "$kernel_dir/.config" \
    2>&1 | tee "$logs/check-hdmi-kernel-before-world.log"
  echo '::endgroup::'
  echo 'A527 kernel compile PASS; starting OpenWrt package/image build.'
fi
if ! make -j"$jobs" V=s >"$logs/build.log" 2>&1; then
  tail -n 100 "$logs/build.log" >&2
  exit 1
fi
# Use the same build's host JSON helper against a throwaway simulated sysfs.
python3 "$repo/$board_ui/tests/test-rpc.py" \
  "$src/staging_dir/host/share/libubox/jshn.sh" "$src/staging_dir/host/bin" \
  2>&1 | tee "$logs/test-luci-board-rpc.log"
release="$src/bin/targets/sunxi/cortexa53"
if [[ "$variant" == pwrseq-950 ]]; then
  # ImageBuilder includes a copy of the kernel .config within its staging
  # tree. Do not recursively count that copy as a second kernel build.
  shopt -s nullglob
  kernel_cfg=("$src"/build_dir/target-*/linux-sunxi_cortexa53/linux-6.18*/.config)
  shopt -u nullglob
  if [[ "${#kernel_cfg[@]}" != 1 ]]; then
    printf 'Expected one primary kernel config, found %d\n' "${#kernel_cfg[@]}" >&2
    printf 'Candidate: %s\n' "${kernel_cfg[@]}" >&2
    exit 2
  fi
  printf 'Checking primary kernel config %s\n' "${kernel_cfg[0]}"
  grep -E '^((# )?CONFIG_(PWRSEQ_SIMPLE|RESET_GPIO))([= ]|$)' "${kernel_cfg[0]}" || true
  grep -Fxq CONFIG_PWRSEQ_SIMPLE=y "${kernel_cfg[0]}" || {
    echo 'Primary kernel does not have built-in MMC simple power sequencing' >&2
    exit 2
  }
  if grep -Eq '^CONFIG_RESET_GPIO=[ym]$' "${kernel_cfg[0]}"; then
    echo "RESET_GPIO is incompatible with this three-cell PM1 GPIO sequence" >&2
    exit 2
  fi
  for setting in CONFIG_SUN55I_A523_CPU_CCU=y \
      CONFIG_ARM_ALLWINNER_SUN50I_CPUFREQ_NVMEM=y CONFIG_CPU_FREQ=y \
      CONFIG_CPUFREQ_DT=y CONFIG_CPU_THERMAL=y CONFIG_PM_OPP=y \
      CONFIG_NVMEM_SUNXI_SID=y CONFIG_CPU_FREQ_GOV_SCHEDUTIL=y; do
    grep -Fxq "$setting" "${kernel_cfg[0]}" || {
      printf 'Missing CPU DVFS kernel setting: %s\n' "$setting" >&2
      exit 2
    }
  done
  if [[ "$hdmi" == 1 ]]; then
    {
      bash "$repo/scripts/check-a5e-hdmi-kconfig.sh" --require-builtins "${kernel_cfg[0]}"
      kernel_dir=$(dirname "${kernel_cfg[0]}")
      dtb="$kernel_dir/arch/arm64/boot/dts/allwinner/sun55i-a527-cubie-a5e.dtb"
      test -s "$dtb" || { echo "Missing compiled A5E HDMI DTB: $dtb" >&2; exit 2; }
      test "$(fdtget -t s "$dtb" /soc/hdmi@5520000 status)" = okay
      test "$(fdtget -t s "$dtb" /display-engine status)" = okay
      fdtget -l "$dtb" /hdmi-connector
    } | tee "$logs/check-hdmi-kernel-dtb.log"
  fi
  if [[ "$installer" == 1 ]]; then
    {
      for setting in CONFIG_BLK_DEV_NVME=y CONFIG_NVME_CORE=y \
          '# CONFIG_NVME_HWMON is not set' \
          '# CONFIG_NVME_MULTIPATH is not set' CONFIG_EXT4_FS=y CONFIG_MSDOS_PARTITION=y CONFIG_PCIE_SUN55I_RC=y \
          CONFIG_AW_INNO_COMBOPHY=y CONFIG_MTD=y CONFIG_MTD_SPI_NOR=y \
          CONFIG_SPI=y CONFIG_SPI_SUN6I=y; do
        grep -Fx "$setting" "${kernel_cfg[0]}" || {
          printf 'Missing installer kernel setting: %s\n' "$setting" >&2
          exit 2
        }
      done
    } | tee "$logs/check-nvme-kernel-config.log"
  fi
fi
image_check_flags=(--require-cpufreq --require-modems --require-diagnostics)
if [[ "$installer" == 1 ]]; then
  image_check_flags+=(--require-nvme-installer)
fi
python3 "$repo/scripts/check-official-aic8800.py" "$release" "$variant" \
  --feed-url "$feed_url" --public-key "$src/public-key.pem" --require-luci-footstrap --require-aic-recovery --require-board-ui \
  "${image_check_flags[@]}" 2>&1 | tee "$logs/check-image.log"
bash "$repo/scripts/prepare-official-aic8800-bundles.sh" "$repo" "$artifacts" "$feed_url" "$logs" "${image_check_flags[@]}"
mkdir -p "$out"
cp "$release"/*radxa_cubie-a5e-{ext4,squashfs}-sdcard.img.gz \
   "$release"/*.manifest "$out/"
cp "$logs/check-image.log" "$out/"
./scripts/feeds list -fs >"$out/feeds.buildinfo"
cp .config "$out/config.resolved"
{
  printf 'upstream_commit=%s\nreference_snapshot=%s\nprofile=radxa_cubie-a5e\nvariant=%s\n' \
    "$upstream" "$reference" "$variant"
  printf 'feed=%s\nluci_default_theme=footstrap\nluci_upstream_commit=%s\naic_recovery=manual\nluci_board_ui=a5e\n' "$feed_url" "$luci_revision"
  printf 'project_commit=%s\nhardware_status=NOT_TESTED\ncpufreq=experimental-a523-dvfs\ncpu_dvfs_patches_commit=2d1342802bfa79174df97f219183d5ad7d1b769b\ncpu_thermal_backstop=95C,100C\nmodem_stack=qualcomm-mhi+mediatek-t7xx+usb-qmi-mbim-ncm-rndis\nmodem_packages=config/modem-packages.txt\ndiagnostic_packages=config/diagnostic-packages.txt\nuclient_patch=openwrt/uclient-pr29\nlibuclient_package_release=3\napk_package_release=2\n' "$(git -C "$repo" rev-parse HEAD)"
  if [[ "$hdmi" == 1 ]]; then
    printf 'image_role=hdmi-console-sd-experimental\nhdmi_driver=unverified-a523-drm-port\nhdmi_tty=tty1\nspi_flash_changes=NONE\n'
  fi
  if [[ "$installer" == 1 ]]; then
    printf 'image_role=nvme-installer-base\nrootfs_partsize_mib=2048\n'
    printf 'armbian_uboot_sha256=%s\narmbian_uboot_bytes=%s\narmbian_patches_commit=%s\n' \
      "$(sha256sum "$donor/armbian-u-boot-sunxi-with-spl.bin" | cut -d' ' -f1)" \
      "$(wc -c < "$donor/armbian-u-boot-sunxi-with-spl.bin")" '76748d10626e751a6d46e8d829399e70d4862c03'
  fi
} >"$out/BUILD-METADATA.txt"
(cd "$out" && sha256sum *.img.gz *.manifest check-image.log feeds.buildinfo config.resolved \
  BUILD-METADATA.txt >SHA256SUMS && sha256sum -c SHA256SUMS)
printf 'Artifact: %s\n' "$out"
