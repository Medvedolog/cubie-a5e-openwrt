# Cubie A5E official-main plus Armbian SPI/NVMe installer (2026-12-22)

**Experimental/untested** build from upstream OpenWrt 91bd90fd9115100ce860df93842b7f5ec38cc122 (Linux 6.18.68, U-Boot v2026.10, sunxi/cortexa53). This does **not** make this derivative an official OpenWrt release. Prior working source: f8145e65458fba52e360bbdb358be42939eb557f (6.18.64). Feeds stay at the previously successful r38527 lock for controlled rebase; build metadata records every revision.

Exact Armbian Cubie A5E U-Boot v2026.10 patches 01–05 are copied from Armbian build 76748d10626e751a6d46e8d829399e70d4862c03, [DRAM PR #11494](https://github.com/armbian/build/pull/11494). They add PCIe/NVMe/SPI boot commands and multi-stage SPL memory checks with 2-GiB, 1-GiB, original and vendor BOOT0 timing sets. **The donor loader is no longer downloaded from a Nov-2026 release**. CI first compiles the patched loader, checks eGON header and size, stores its SHA256 and length, patches those pins into the isolated installer package, embeds the same loader into the hybrid SD/NVMe payload and verifies checksums again during publication.

Our AIC8800 SDIO package r6 with 090 MMC clock and 100 radiotap/FORTIFY patches is preserved, alongside DTS PM1 pwrseq/BLDO1 and 35MHz maximum. Armbian's always-on BLDO1 change is intentionally not folded in before an isolated SDIO A/B test. Bluetooth disabled.

**Risk:** full build, published artifacts and checksum checks are not a physical SPI->NVMe boot test. Installer erases the selected NVMe disk, SPI flashing is opt-in with backup and FEL/UART recovery; do not flash SPI without recovery equipment. Previous released binaries remain immutable.

## Follow-up 2026-12-22

Apply Armbian's BLDO1 regulator-always-on wiring to Wi-Fi (patches.backports/34, retained as our 952). SPI NOR DT retains jedec,spi-nor and adds CLDO1 1.8V vcc-supply, consistent with Armbian's Nov 20 fix. Installer CLI now requires exact loader SHA-256 and length rather than accepting an outdated binary by default; host test fixture exercises the same explicit pins. Wi-Fi still uses the measured 35MHz SDIO cap, not Armbian's unverified 40MHz on this OpenWrt build.

Armbian's radxa-aic8800 extension currently downloads latest Radxa Debian DKMS/firmware. That Debian release was refreshed 2026-12-14; upstream radxa-pkg/aic8800 commits since our 89f865b8 base modify Debian packaging/patches, not src/ directly. Per-chip firmware directories require an isolated image/driver migration rather than copying the DKMS patch onto our flat OpenWrt firmware layout. See driver audit for excluded Ubuntu-only, PCIe/USB, Linux 7.x and Bluetooth patches.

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
