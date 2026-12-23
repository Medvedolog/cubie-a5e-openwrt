# Cubie A5E board status and CPU frequency

Install `luci-app-a5e-board`. **Status → Overview → Board** shows kernel
temperatures, per-core CPU utilization, current CPU policy frequencies and
governors. CPU utilization is calculated from `/proc/stat` deltas every five
seconds. The overview keeps a rolling five-minute history in the browser
while the page remains open; it does not write samples to flash.

**System → CPU frequency** edits one policy at a time, using only the
kernel-advertised governors and OPP frequency limits. The experimental
A523/A527 DVFS stack adds the CPU CCU, SID speed-bin selection, Allwinner
BSP V0.71 OPP tables and the AXP717/AXP323 CPU supply assignments. CPUs 0–3
share the little-cluster policy; CPUs 4–7 share the big-cluster policy.
The build enables the `schedutil` governor alongside the other standard
CPUFreq governors; the UI enumerates the governors actually exposed by the
running kernel.

The Device Tree carries a thermal backstop: at 95 °C both clusters are
forced deeper into cooling states; at 100 °C the big cluster is constrained
further. The official aluminum enclosure has a substantial passive heatsink,
so these thresholds are a safety backstop, not an expectation that the stock
case will reach them. Verify temperatures and throttling under sustained
all-core load on the actual enclosure. The UI can select only kernel-advertised
values; it does not invent frequencies, voltages or overclock settings.
Manual settings last until reboot. Hardware validation of PLL transitions,
voltage scaling, SID speed-bin decoding and thermal behaviour is still required.

The packaged rpcd ACL grants only `status` to read access. Only a session
granted write access for this application may call its two narrowly scoped
settings methods. Limits are written in an order that avoids invalid
intermediate ranges; rejected or mismatched changes are read back and the
previous limits restored when possible. No generic file, UCI, or command
access is granted.

Adapted in design and LuCI structure from Medvedolog's GPL-2.0-only
[Orange Pi board panel and CPU frequency page](https://github.com/Medvedolog/opiz3-wlan-backport/tree/29b6faf6b08a2b62097e509eb0fa62720ab48996/package/luci/luci-app-opiz3-status).
The board panel discovers readings and available controls live; it does not
write boot defaults or alter the kernel thermal policy.

Host test with OpenWrt's native host `jshn` (no real sysfs writes):

```sh
python3 tests/test-rpc.py /path/to/host/share/libubox/jshn.sh /path/to/host/bin
```
