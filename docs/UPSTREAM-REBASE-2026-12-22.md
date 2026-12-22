# Cubie A5E official-main rebase (2026-12-22)

**Experimental/untested** build from upstream OpenWrt 91bd90fd9115100ce860df93842b7f5ec38cc122 (Linux 6.18.68, U-Boot 2026.10, sunxi/cortexa53). This does **not** make the derivative image an official OpenWrt release. Prior tested source: f8145e65458fba52e360bbdb358be42939eb557f (6.18.64). Feeds remain fixed at the previously successful r38527 lock for initial isolated rebase; their revisions are recorded in the artifacts. Do not mix kmods with official rolling feeds.

U-Boot DRAM source is Armbian build 76748d10626e751a6d46e8d829399e70d4862c03, [DRAM PR #11494](https://github.com/armbian/build/pull/11494), exact 03/04/05 patches vendored in patches/armbian/u-boot-v2026.10-a5e/. 2-GiB TPR set is primary; first fallback suits reported 1-GiB boards, later fallbacks use original and BOOT0 parameters. Upstream Armbian tests do not establish that the OpenWrt image boots any particular A5E revision. This classic build retains the stock OpenWrt boot/storage command set rather than enabling Armbian SPI/NVMe boot.

Wi-Fi stays on our AIC8800 package r6 with 090 MMC clock and 100 radiotap/FORTIFY patches. OpenWrt's stock Wi-Fi DTS lacks PM1 reset and BLDO1 vqmmc; we retain patch 950, which matches Armbian's essential PM1 pwrseq/BLDO1 wiring. The separate Armbian always-on BLDO1 change is *not* merged into this first hardware comparison; validate it in A/B testing to avoid masking SDIO -110 regressions. Bluetooth is disabled.

Do not flash SPI. Test on spare SD and compare cold starts, UART SPL memory test, AIC8800 SDIO enumeration and -110 frequency, Ethernet, wireless AP/STA, ext4/squashfs and ImageBuilder. Publication is pre-release only after all image/ABI/signed-feed checks pass.

## Follow-up 2026-12-22

The full Armbian Cubie A5E U-Boot v2026.10 board patch series 01-05 now applies in this classic SD build, including PCIe/NVMe/SPI commands and DRAM test/fallback, **but no SPI writing and no NVMe installation utility**. As in the NVMe image, the Armbian A5E BLDO1 regulator-always-on patch is added to stabilize Wi-Fi power. OpenWrt's measured SDIO 35MHz maximum and our 090/100 driver fixes remain. All changes still need real board testing.
