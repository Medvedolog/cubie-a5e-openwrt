# Vendored Armbian U-Boot v2026.10-sunxi64 PCIe/NVMe patch stack

Source: https://github.com/armbian/build/tree/2bf2bfa84162f2f388570a29266877eac49e4041/patch/u-boot/v2026.10-sunxi64
Pinned upstream commit: `2bf2bfa84162f2f388570a29266877eac49e4041`

These eight original Armbian patches supply the A523 clock, PCIe/ComboPHY
device-tree nodes, PHY and DesignWare PCIe drivers, PCIe link and switch
fixes, and NVMe boot targets that upstream U-Boot v2026.10 lacks.
They must precede the board-specific 01-05 series in the hybrid installer.
Only the hybrid branch consumes these files. Original patch authors and
Signed-off-by statements are preserved in each patch.

The microSD-only branch intentionally keeps the DRAM patches 03-05 and
does not enable PCIe/NVMe U-Boot drivers.

Build success is not a hardware validation of SPI NOR writes, DRAM variants,
PCIe link training, NVMe boot or Wi-Fi.
