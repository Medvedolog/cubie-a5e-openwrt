# Cubie A5E official-main rebase (2026-12-22)

**Experimental/untested** build from upstream OpenWrt 91bd90fd9115100ce860df93842b7f5ec38cc122 (Linux 6.18.68, U-Boot 2026.10, sunxi/cortexa53). This does **not** make the derivative image an official OpenWrt release. Prior tested source: f8145e65458fba52e360bbdb358be42939eb557f (6.18.64). Feeds remain fixed at the previously successful r38527 lock for initial isolated rebase; their revisions are recorded in the artifacts. Do not mix kmods with official rolling feeds.

U-Boot DRAM source is Armbian build 76748d10626e751a6d46e8d829399e70d4862c03, [DRAM PR #11494](https://github.com/armbian/build/pull/11494), exact 03/04/05 patches vendored in patches/armbian/u-boot-v2026.10-a5e/. 2-GiB TPR set is primary; first fallback suits reported 1-GiB boards, later fallbacks use original and BOOT0 parameters. Upstream Armbian tests do not establish that the OpenWrt image boots any particular A5E revision. This classic build retains the stock OpenWrt boot/storage command set rather than enabling Armbian SPI/NVMe boot.

Wi-Fi stays on our AIC8800 package r6 with 090 MMC clock and 100 radiotap/FORTIFY patches. OpenWrt's stock Wi-Fi DTS lacks PM1 reset and BLDO1 vqmmc; we retain patch 950, which matches Armbian's essential PM1 pwrseq/BLDO1 wiring. The separate Armbian always-on BLDO1 change is *not* merged into this first hardware comparison; validate it in A/B testing to avoid masking SDIO -110 regressions. Bluetooth is disabled.

Do not flash SPI. Test on spare SD and compare cold starts, UART SPL memory test, AIC8800 SDIO enumeration and -110 frequency, Ethernet, wireless AP/STA, ext4/squashfs and ImageBuilder. Publication is pre-release only after all image/ABI/signed-feed checks pass.

## Follow-up 2026-12-22

The full Armbian Cubie A5E U-Boot v2026.10 board patch series 01-05 now applies in this classic SD build, including PCIe/NVMe/SPI commands and DRAM test/fallback, **but no SPI writing and no NVMe installation utility**. As in the NVMe image, the Armbian A5E BLDO1 regulator-always-on patch is added to stabilize Wi-Fi power. OpenWrt's measured SDIO 35MHz maximum and our 090/100 driver fixes remain. All changes still need real board testing.

## AIC8800 SDIO December 2026 reconciliation (r7)

Radxa's 2026-12-14 packaging release `5.0+git20260123.5f7be68d-12`
is 48 Git commits ahead of the pinned March 10, 2026 vendor source.
GitHub's compare shows **no changes under `src/`**, only Debian
packaging/build patches. Keep the existing source archive and verified
SHA-256 but port the relevant fixes:

- `110-sdio-per-chip-firmware-path.patch`: verbatim Radxa
  `fix-sdio-per-chip-firmware-path.patch`, select one of five folders by
  detected SDIO chip ID, with a manual `aic_fw_path` override.
- `115-remove-vendor-nproc-oversubscription.patch`: verbatim Radxa
  `fix-build-on-low-memory-devices.patch` (removes forced `-j$(nproc)`
  in nested Kbuild Makefiles; OpenWrt controls parallelism).
- `120-sdio-firmware-override-termination.patch`: local follow-up to
  NUL-terminate the firmware path parameter with `snprintf`.
- Move the firmware files into
  `/lib/firmware/aic8800/sdio/{aic8800,aic8800D80,aic8800D80N,aic8800D80X2,aic8800DC}/`.
  No cross-chip filename overwrites. An ext4 image checker and three
  fixture tests enforce this package layout.
- Keep 090 (35MHz host clock) and 100 (FORTIFY/radiotap), unchanged.
  BLDO1 (1.8V) and PM1 (200ms) DT fixes are maintained separately.

Deliberately **not** copying Linux 6.19/7.x build compatibility patches,
USB ID/firmware fixes, unrelated PCIe code, or Armbian's Ubuntu DKMS
installer into the Linux 6.18 OpenWrt SDIO module. New revision is r7
of the OpenWrt package, **not** a new raw vendor firmware source.

Status: pending CI and real A5E hardware verification. Check `dmesg`
for firmware paths, `iw dev`, `wifi status`, and the manual
`aic8800-recover --check` tool. Do not mix signed APK kmods across
snapshot/kernel ABIs.
