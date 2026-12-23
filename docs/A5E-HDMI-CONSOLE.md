# Cubie A5E A527 HDMI + USB keyboard console (EXPERIMENTAL)

**Not yet functional / hardware unverified.** Branch: `work/a5e-hdmi-console-experimental`.
The verified SPI -> NVMe boot path is **not modified or reflashed**.
The experiment builds **microSD only** (`A5E_NVME_INSTALLER=0`) and has
its own CI workflow, with no release-publishing step.
This feature requires a new Linux kernel and DTB; enabling getty/tty1 alone
on the existing Linux 6.18.68 image cannot produce HDMI output.

## Implementation track

- Enable kernel VT/fbcon/USB HID and full native DRM SUN4I + DW-HDMI as built-ins,
  from `config/a5e-hdmi-kconfig.txt`, selected by `A5E_HDMI_EXPERIMENTAL=1`.
- Port the upstream 6.18.55 A523 display engine, TCON, HDMI Inno PHY,
  IOMMU/RCQ, and fixes, pinned to:
  https://github.com/ut-slayer/orangepi-4a-mainline/commit/7c167445a11da34a3abeb4d74d99dacbbc1cfb67
  using `scripts/import-a5e-hdmi-patches.sh`.
  Preserve source patch authorship. DO NOT use the Orange Pi 4A board-DTS
  or its U-Boot BSP framebuffer addresses: the Cubie A5E uses a different
  board and mainline U-Boot v2026.10.
- Cubie-specific HDMI enablement patch: `patches/a5e-hdmi/`.
  Its CMA low-memory placement and IOMMU mapping are **bring-up candidates**
  taken from a different A523-family board; they require board-level testing.
- Local console: `tty1::askfirst:/usr/libexec/login.sh` (keyboard login),
  and `tty12::respawn:/sbin/logread -f` (full syslog on Alt-F12).
  Existing serial `ttyS0` remains available. Log output begins when the
  virtual terminal is opened; Linux/SPL/U-Boot boot messages on HDMI from
  power-on are NOT supported by this image without U-Boot display init.
- **No release** until the kernel patch stack applies cleanly, `make`
  builds, DTB HDMI graph is present, SSH/NVMe are unaffected, and an actual
  HDMI monitor and USB keyboard display and accept `tty1` logins.

## Board-specific risk

The display stack touches power domains and DMA/IOMMU. PCIe/NVMe must retain
their currently verified boot configuration. Never install an unverified
experimental image over the only working NVMe root. Test from a separate
microSD first; keep known-good media and the SPI dump on another computer.

## Hardware acceptance tests

```sh
cat /proc/cmdline
cat /proc/tty/drivers
ls -l /dev/fb0 /dev/dri/card0 /dev/tty1
dmesg | grep -Ei 'drm|sun4i|sun55i|hdmi|framebuffer|fbcon|hid|input|keyboard'
cat /proc/partitions
```

Acceptance: monitor displays readable kernel/boot log and OpenWrt tty1,
USB keyboard accepts root login and commands, Ethernet/SSH stays usable, NVMe
remains available. Bootloader messages before Linux are **not** guaranteed
because mainline A5E U-Boot does not currently initialize HDMI framebuffer.
