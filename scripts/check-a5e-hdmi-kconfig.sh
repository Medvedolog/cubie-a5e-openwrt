#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
#
# Audit the final A527 HDMI kernel input configuration *before* building the
# cross-toolchain. Fail if Linux 6.18.68 would ask ANY interactive Kconfig
# questions or drop required built-ins. Only a temporary copy is normalized.
set -Eeuo pipefail

require_hdmi_builtins() {
  local config=$1 setting failed=0
  test -s "$config" || { echo "Missing effective kernel config: $config" >&2; return 2; }
  for setting in CONFIG_VT=y CONFIG_VT_CONSOLE=y CONFIG_DRM=y \
      CONFIG_DRM_SUN4I=y CONFIG_DRM_SUN8I_DW_HDMI=y CONFIG_DRM_SUN8I_MIXER=y \
      CONFIG_DRM_FBDEV_EMULATION=y CONFIG_FRAMEBUFFER_CONSOLE=y CONFIG_SUN50I_IOMMU=y \
      CONFIG_INPUT=y CONFIG_HID_SUPPORT=y CONFIG_HID=y CONFIG_HID_GENERIC=y \
      CONFIG_USB=y CONFIG_USB_HID=y; do
    if ! grep -Fx "$setting" "$config"; then
      printf 'Missing built-in A527 HDMI/console setting: %s\n' "$setting" >&2
      failed=1
    fi
  done
  if ! grep -Fxq '# CONFIG_UCLAMP_TASK is not set' "$config"; then
    echo 'A527 HDMI kernel must explicitly disable UCLAMP_TASK' >&2
    failed=1
  fi
  if grep -Eq '^CONFIG_SUN55I_IOMMU=[ym]$' "$config"; then
    echo 'A527 HDMI kernel must not enable the competing SUN55I IOMMU driver' >&2
    failed=1
  fi
  return "$failed"
}

if [[ ${1:-} == --require-builtins ]]; then
  [[ $# -eq 2 ]] || { echo "usage: $0 --require-builtins KERNEL_CONFIG" >&2; exit 2; }
  require_hdmi_builtins "$2"
  exit
fi

[[ $# -ge 2 && $# -le 3 ]] || {
  echo "usage: $0 OPENWRT_SRC LOG_DIR [fast|full]" >&2
  exit 2
}
src=$(cd "$1" && pwd)
mkdir -p "$2"
log_dir=$(cd "$2" && pwd)
mode=${3:-fast}
case "$mode" in fast|full) ;; *) echo "Invalid Kconfig audit mode: $mode" >&2; exit 2 ;; esac

kernel="$src/build_dir/target-aarch64_cortex-a53_musl/linux-sunxi_cortexa53/linux-6.18.68"
test -f "$kernel/Kconfig" || { echo "Missing prepared Linux 6.18.68 kernel: $kernel" >&2; exit 2; }
test -f "$src/.config" || { echo "Missing OpenWrt .config" >&2; exit 2; }
test -f "$src/scripts/kconfig.pl" || { echo "Missing OpenWrt kconfig.pl" >&2; exit 2; }
work=$(mktemp -d "$log_dir/kconfig-audit.XXXXXX")
trap 'rm -rf "$work"' EXIT

# Mirrors LINUX_CONF_CMD from pinned OpenWrt include/target.mk.
# Precedence: generic -> sunxi -> cortexa53, with later fragments winning.
fragments=(
  "$src/target/linux/generic/config-6.18"
  "$src/target/linux/sunxi/config-6.18"
  "$src/target/linux/sunxi/cortexa53/config-6.18"
)
for fragment in "${fragments[@]}"; do
  test -s "$fragment" || { echo "Missing kernel config fragment $fragment" >&2; exit 2; }
done
perl "$src/scripts/kconfig.pl" + + "${fragments[@]}" >"$work/.config.target"
# Mirrors Kernel/Configure/Default from pinned OpenWrt kernel-defaults.mk.
awk '/^(#[[:space:]]+)?CONFIG_KERNEL/{sub("CONFIG_KERNEL_","CONFIG_");print}' \
  "$src/.config" >>"$work/.config.target"
printf '%s\n' '# CONFIG_KALLSYMS_ALL is not set' 'CONFIG_KALLSYMS_UNCOMPRESSED=y' \
  >>"$work/.config.target"

: >"$work/.config.override"
if [[ "$mode" == full ]]; then
  test -s "$src/tmp/.packageinfo" || {
    echo 'Full Kconfig audit requires OpenWrt .packageinfo after feeds/install and defconfig' >&2
    exit 2
  }
  perl "$src/scripts/package-metadata.pl" kconfig "$src/tmp/.packageinfo" \
      "$src/.config" 6.18 >"$work/.config.override"
fi
perl "$src/scripts/kconfig.pl" 'm+' '+' "$work/.config.target" /dev/null \
  "$work/.config.override" >"$work/kernel.config"
cp "$work/kernel.config" "$log_dir/kconfig-${mode}-input.config"

# Linux's own scripts/kconfig/conf --listnewconfig checks exactly those
# visible unset symbols which --syncconfig would otherwise prompt for.
# Only host gcc/flex/bison are used, not the OpenWrt cross-toolchain.
report="$log_dir/kconfig-${mode}-unanswered.txt"
diagnostics="$log_dir/kconfig-${mode}-diagnostics.txt"
if ! KCONFIG_CONFIG="$work/kernel.config" \
    make -s -C "$kernel" ARCH=arm64 CC=gcc HOSTCC=gcc listnewconfig \
      >"$report" 2>"$diagnostics"; then
  echo "::error::Kernel Kconfig parser failed in $mode mode" >&2
  tail -n 100 "$diagnostics" >&2
  exit 1
fi

if [[ -s "$report" ]]; then
  echo "::error::Kconfig has unanswered visible options BEFORE toolchain compilation ($mode)" >&2
  cat "$report" >&2
  echo "Pin these explicitly in config/a5e-hdmi-kconfig.txt, then rerun the audit." >&2
  exit 1
fi
# listnewconfig cannot catch an explicit value dropped by a disabled parent.
# Resolve on the temporary config only after the unanswered-symbol check.
if ! KCONFIG_CONFIG="$work/kernel.config" \
    make -s -C "$kernel" ARCH=arm64 CC=gcc HOSTCC=gcc olddefconfig \
      >>"$diagnostics" 2>&1; then
  echo "::error::Failed to resolve effective Kconfig in $mode mode" >&2
  tail -n 100 "$diagnostics" >&2
  exit 1
fi
cp "$work/kernel.config" "$log_dir/kconfig-${mode}-effective.config"
if ! require_hdmi_builtins "$work/kernel.config"; then
  echo "::error::Required built-ins missing from resolved Kconfig ($mode), before toolchain" >&2
  exit 1
fi
echo "Kconfig $mode audit PASS: no interactive options; required built-ins verified"
printf 'mode=%s\nresult=PASS\nnew_unanswered_options=0\nkernel=6.18.68\n' "$mode" \
  >"$log_dir/kconfig-${mode}-result.txt"
