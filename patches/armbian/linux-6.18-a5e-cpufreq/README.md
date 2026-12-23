# Cubie A5E CPU frequency scaling (DVFS) patch stack

This is a pinned, complete backport of the A523/A527 CPU clock and speed-bin
DVFS series from Armbian's Linux 6.18 patch set.

Source commit: https://github.com/armbian/build/tree/2d1342802bfa79174df97f219183d5ad7d1b769b/patch/kernel/archive/sunxi-6.18/patches.armbian

The stack is applied in this order to OpenWrt Linux 6.18:
1. A523 CCU update-bit support, DT bindings, clock-controller driver and CPU clock nodes.
2. SID speed-bin OPP binding, cpufreq-dt blocklist, A523 support in sun50i-cpufreq-nvmem.
3. Allwinner BSP vf-table V0.71 OPPs and Cubie A5E CPU regulator supplies.
4. Cubie A5E CPU thermal backstop at 95 C and 100 C.

The existing OpenWrt 6.18 patch 106 already provides CPU #cooling-cells and
A523 thermal zones; it is a prerequisite and is not duplicated here. The
build script enables SUN55I_A523_CPU_CCU and verifies the resolved kernel
config and resulting DTB.

The OPP tables use the A523 family SID speed grade at offset 0x48 and the
matching AXP717/AXP323 CPU rails. The thermal backstop is essential: Armbian
reports fanless all-core thermal runaway without it. It forces both clusters
deeper into cooling states at 95 C and applies a stronger big-cluster limit
at 100 C.

This enables kernel-advertised CPU policies for the LuCI board panel; it does
not constitute hardware validation of PLL transitions, voltage scaling,
SID speed-bin decoding or thermal behaviour. Keep the release experimental
until tested on the actual Cubie A5E board with its cooling arrangement.
