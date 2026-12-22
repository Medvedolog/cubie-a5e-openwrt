# OpenWrt for the Radxa Cubie A5E (Allwinner A527) with onboard Wi-Fi

**[Русская версия / Russian version](README.ru.md)**

OpenWrt builds for the Radxa Cubie A5E (Allwinner A527) with onboard AIC8800D80 SDIO Wi-Fi.
These are project builds, not official OpenWrt images.

**[Download the r7 microSD build](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-main-20261222-aic8800-sd-192d1921-51139149622-1)** · **[Separate experimental NVMe installer](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-r38527-nvme-installer-f49ef608-45340647472-1)** · [Older r6 SD images](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-test)

> **r7 status (2026-12-22):** the build passed CI; the image has not yet been tested on hardware. An earlier ext4 microSD build booted on a Cubie A5E V1.1 with 4 GB Micron RAM, but the AIC8800D80 hit SDIO `-110` on some cold boots. This does not establish reliable Wi-Fi, support for all board revisions, or standalone NVMe boot. See the [Wi-Fi field report (Russian)](docs/AIC8800-SDIO-WIFI.ru.md).

## Why a source build

r7 uses pinned OpenWrt main commit `91bd90fd9115`, project patches, AIC8800 SDIO and a patched U-Boot. The older r6 images were built on a different baseline based on [OpenWrt PR #23296](https://github.com/openwrt/openwrt/pull/23296). See the individual release notes for exact build details.

For r7, use its [matching signed APK feed](https://raw.githubusercontent.com/Medvedolog/cubie-a5e-openwrt/apk-feed/cubie-a5e-pkgs-192d1921cd45-51139149622-1/packages.adb) and the ImageBuilder attached to its release. Do not mix kernel modules with other builds or a rolling snapshot.

## Status

The hardware observations below are from earlier builds, not r7.

| Function | Status |
|---|---|
| Image builds in CI | yes; image checks pass but do not verify hardware behaviour |
| Boots from microSD | **confirmed:** ext4 rootfs on the 4 GB Micron test board |
| eth0 (LAN, 192.168.1.1) / eth1 (WAN, DHCP) | configuration present; both Ethernet ports not fully tested |
| Wi-Fi AP / client, 2.4 GHz | not tested |
| Wi-Fi 5 GHz / AIC8800D80 | **partial:** SDIO and firmware/PHY work on some boots; `-110` on others; AP/client/DHCP not validated |
| USB 2.0 ports | not tested |
| USB 3.0 SuperSpeed | not available in this image (see below) |
| M.2 NVMe | not tested |
| reboot / power-off / sysupgrade | not tested |

**Board revisions and RAM.** Owners report that mainline U-Boot does not
boot every revision: the DRAM timings depend on the memory chips. The older r6
images add a fallback parameter set and one image per known memory
profile (`dram-universal`, `dram-micron-4g-m6`, …); boards that still do
not boot need a UART log (see [docs/COMMUNITY-FINDINGS.md](docs/COMMUNITY-FINDINGS.md#1-boot-dram-parameters-depend-on-the-board-revision)).

**USB 3.0 or NVMe.** The A527 has one combo PHY shared by the M.2 slot and
the USB 3.0 port (hardware limit). This image uses it for PCIe (M.2 NVMe),
like the Radxa BSP default; the USB-A ports work as USB 2.0. A USB3 variant
is planned ([PORTING-NOTES §4](docs/PORTING-NOTES.md#4-usb-what-works-and-what-does-not)).

## Download

| Track | Which file to use |
|---|---|
| [r7 microSD build](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-main-20261222-aic8800-sd-192d1921-51139149622-1) | For a first test, write `cubie-a5e-main-20261222-aic8800-ext4-sdcard.img.gz` to a spare microSD. Squashfs is also available. Do not use either image for sysupgrade, SPI, eMMC or NVMe. |
| [r38527 NVMe installer](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-r38527-nvme-installer-f49ef608-45340647472-1) | A separate experiment for the 4 GiB model; the boot file is `a5e-hybrid-microsd-installer.img.gz`. Not tested on hardware; installing erases the selected SSD. Read the release notes and start with the read-only check. NVMe boot without microSD is unverified. |
| [Older r6 SD images](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-test) | Comparison and fallback set, including `dram-universal` and `dram-micron-4g-m6`. These are neither r7 nor the NVMe installer. |

Verify the checksums in the selected release before writing an image. For r7, report the board revision, memory size and type, cold boot result and Wi-Fi behaviour.

## Repository layout

| Path | What |
|---|---|
| `target/`, `package/` | files added to the OpenWrt tree: Wi-Fi power sequence (DTS), U-Boot DRAM fallback, the `aic8800` package |
| `patches/openwrt/` | changes to files of the OpenWrt tree (PCI feature of the subtarget) |
| `config/diffconfig` | build configuration |
| `scripts/check-image.py` | checks of the built image (DTB in the FIT image, rootfs, kernel config) |
| `.github/workflows/build.yml` | legacy r6 build: pinned PR #23296, our files, `make`, checks |
| `docs/` | [AIC8800/SDIO field report (RU)](docs/AIC8800-SDIO-WIFI.ru.md), [manual recovery (RU)](docs/AIC8800-RECOVERY.ru.md), [hardware test plan](docs/TEST-PLAN.md), [roadmap](docs/ROADMAP.md), [porting notes](docs/PORTING-NOTES.md), [GitHub build guide (RU)](docs/GITHUB-ACTIONS-GUIDE.ru.md) |

The build runs on GitHub's runners or on a self-hosted runner
(`workflow_dispatch` input `runner`). Packages are signed with the
`APK_SIGN_KEY` repository secret (EC P-256 private key); without it a
throw-away key is used and nothing is published.

## Wi-Fi field findings

- Physical microSD host: `4020000.mmc`; onboard Wi-Fi host: `4021000.mmc`. The enumerated `mmc0/mmc1` names can swap between boots.
- Successful AIC8800 SDIO I/O was measured at **33.33 MHz actual** (35 MHz requested). The vendor override to 150 MHz has been disabled.
- The onboard MAC `fc:23:cd:03:8e:78` was stable across the reboots examined. A test-branch UCI fix uses the MAC to prevent duplicate `radioX` sections caused by renumbered MMC paths.
- A **manual-only** `aic8800-recover --check/--run` has been added, inspired by OPIZ3. It targets only `4021000.mmc` but is **not yet tested on the board**. Run recovery only over UART or wired Ethernet.
- Firmware upload timeout `-110` is still under investigation. Planned isolated A/B tests: 25 MHz SDIO, BLDO1 supply, MMC power sequence and manual recovery.

See the [full field report](docs/AIC8800-SDIO-WIFI.ru.md), [recovery instructions](docs/AIC8800-RECOVERY.ru.md), and [test plan](docs/TEST-PLAN.md).

## Plan

Full plan with tasks and status: [docs/ROADMAP.md](docs/ROADMAP.md).

1. First image that builds — done (test pre-release `cubie-a5e-test`).
2. First boot on hardware: both Ethernet ports, USB, NVMe, reboot,
   sysupgrade.
3. Wi-Fi: AP and client, 2.4 and 5 GHz, WPA2/WPA3, cold start.
4. Maintain the ImageBuilder and per-build signed APK feed; both are already published for r7.

## Acknowledgements

- [OpenWrt](https://openwrt.org) and its sunxi maintainer Zoltan Herpai
  for the A527/T527 support this build is based on.
- [ImmortalWrt](https://github.com/immortalwrt/immortalwrt): the
  `aic8800` package and the first A527/Cubie A5E support.
- [Radxa](https://github.com/radxa): the board, the BSP and
  [radxa-pkg/aic8800](https://github.com/radxa-pkg/aic8800).
- The mainline Linux developers of the Allwinner sun55i (A523/A527/T527)
  support.

## License

GPL-2.0 ([LICENSE](LICENSE)). Files taken from other projects keep their
authors and licenses.
