# Cubie A5E WWAN and M.2 modem support

The official NVMe-installer build carries the cellular stack used by the
tested OPIZ3 image, plus native PCIe modem support for the A5E kernel.

## Linux transport mapping

| Module | Preferred transport | Kernel packages |
|---|---|---|
| Foxconn T99W175 (Snapdragon X55) | PCIe / MHI | `kmod-mhi-bus`, `kmod-mhi-pci-generic`, `kmod-mhi-wwan-ctrl`, `kmod-mhi-wwan-mbim`, `kmod-mhi-net`, `kmod-wwan` |
| Foxconn T77W968 / Dell DW5821e (Snapdragon X20) | USB QMI/MBIM + serial | `kmod-usb-net-cdc-mbim`, `kmod-usb-serial-option`, `kmod-usb-serial-wwan` |
| Fibocom FM350-GL (MediaTek T700) | PCIe / T7xx | `kmod-mtk-t7xx`, `kmod-wwan` |

The FM350 USB composition also has option serial binding and RNDIS support
in the image. Its PCIe driver is **T7xx**, not Qualcomm MHI.
T77W968 exposes QMI in USB configuration 1 and MBIM in configuration 2,
with AT/NMEA/DIAG serial ports in both. The A5E USB Type-A port remains
USB 2.0 when PCIe is selected, so T77W968 can be used through a suitable
M.2-to-USB adapter while an NVMe SSD occupies the onboard slot. Linux 6.18's
generic MHI PCI ID table does not identify T77W968 as an MHI PCI device. T99W175 is explicitly
identified in the Linux 6.18 generic MHI PCI table.

## USB modem coverage

The package manifest is shared by the image build, the signed APK feed,
and the ImageBuilder smoke test. It includes the OPIZ3-tested QMI, MBIM,
NCM, RNDIS, CDC Ethernet, USB serial, ACM and ModemManager stack, plus
`uqmi`, `umbim`, `qmi-utils`, `usb-modeswitch`, `comgt`, LuCI
protocol handlers and diagnostic tools. The image also installs an idempotent UCI-defaults hook that adds the logical `modem` and `wwan` interfaces to the WAN firewall zone, matching the tested OPIZ3 uplink behavior.

The list is maintained in `config/modem-packages.txt`. The image manifest
checker and signed-feed verifier both fail the build if any listed package
is missing. This prevents shipping a feed that contains only part of the
modem stack or an ImageBuilder that silently omits those drivers.

## A5E hardware constraints

The onboard connector is M.2 M-Key 2230, PCIe 2.0 x1, intended for NVMe.
The three WWAN cards are B-Key 3042/3052 and cannot be inserted directly.
A suitable M-Key-host to B-Key-modem adapter is required, with PCIe lane,
PERST/CLKREQ/WAKE, 3.3 V and SIM/eSIM wiring handled correctly. The A5E M.2
connector does not route the modem's USB or SIM signals; a bare mechanical
key adapter is insufficient.

There is only one onboard M.2 connector. NVMe SSD and a PCIe WWAN card
therefore cannot both occupy it simultaneously without a separate PCIe
switch/bridge solution, which is not part of this build and is not validated.
The USB 3.0 Type-A high-speed lane is multiplexed with PCIe; when PCIe is
selected, Type-A operates in USB 2.0 mode. The USB 2.0 Type-C OTG port is a separate possible host path only when the board is powered through GPIO/PoE and the OTG controller is configured for host mode; the stock device tree uses peripheral mode while Type-C is the power input.

The NVMe-installer build enables the A5E PCIe root complex and builds the
NVMe core/host driver into the kernel with multipath and NVMe hwmon disabled.
This preserves the existing fix for the Linux 6.18 `NVME_MULTIPATH`
configuration prompt. The MHI and T7xx drivers remain loadable modules.

## Which modem can run alongside NVMe?

- T77W968: yes, over USB QMI or MBIM through an external USB adapter. It
  supports USB 2.0/3.0; on A5E with PCIe selected the Type-A port is USB 2.0.
- FM350-GL: possible over USB 2.0 in RNDIS+AT composition (modes 40/41), but
  the vendor labels USB as debug and the upstream driver notes limitations
  on some modem-control requests. Treat this as a fallback to validate.
- T99W175: no practical USB data fallback; use PCIe/MHI. That requires the
  single M.2 connector, so it cannot share that connector with the NVMe SSD.

A PCIe switch/bridge could theoretically fan out one upstream lane to an SSD
and modem, but it is a separate hardware design with power, reset, boot and
link-training implications. It is not included or validated here.

**Hardware validation still required:** actual B-Key adapter wiring, SIM
routing, modem power peaks, PCIe link training at Gen2 x1, firmware state,
and concurrent operation with USB devices. Software inclusion is not a
claim that all three modem cards have been electrically validated on A5E.
