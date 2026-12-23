# Натурные испытания Cubie A5E: PCIe, NVMe, SPI и установщик (23.12.2026)

> Источник: вывод команд SSH с реальной **Radxa Cubie A5E**, присланный испытателем 23 декабря 2026 года. Без удалённого доступа к устройству. **Это наблюдения установленного старого образа**, а не подтверждение новой сборки ветки `work/a5e-official-nvme-installer`.
>
> Статус: **PCIe/NVMe enumeration PASS; NVMe sequential READ PASS; installer `--check` PASS; NVMe install+SHA readback+ext4 growth PASS; NVMe-only boot NOT TESTED; SPI flash NOT TESTED.**

## Испытательная платформа

| Параметр | Наблюдение |
| --- | --- |
| Device tree model | `Radxa Cubie A5E` |
| Система | `OpenWrt SNAPSHOT, r0-91bd90f` |
| Ядро | `6.18.68`; `Linux OpenWrt 6.18.68 #0 SMP Tue Dec 22 10:07:13 2026 aarch64 GNU/Linux` |
| BusyBox | `1.38.0` |
| Rootfs | `mmcblk1p2`, ext4 на microSD; подтверждено установщиком |
| microSD | `mmcblk1`, 60440576 KiB; `mmcblk1p1` 20480 KiB; `mmcblk1p2` 2097152 KiB |
| NVMe | `/dev/nvme0` char device; `/dev/nvme0n1` block device |
| NVMe PCI vendor:device | `1e0f:0001`; class `0x010802` |
| NVMe size | 250069680 × 512 B = 128035676160 B (~128.0 GB decimal / ~119.24 GiB); `/proc/partitions` shows 125034840 KiB |
| Logical block size | 512 B |
| Read-only flag | `0` |
| NVMe major:minor | `stat -c '%t:%T' /dev/nvme0n1` → `103:0` (hex); `ls -l` shows `259, 0` (decimal) |
| SPI NOR | `/dev/mtd0`, onboard 16 MiB SPI0 CS0; **eligible as reported by installer**, not flashed |
| Root password | OpenWrt startup warns **root password unset**; tester should set `passwd` |

Аппаратная ревизия, производитель DRAM и прошивка NVMe SSD в предоставленном журнале **не определены**. Модель NVMe SSD позднее установлена по выводу parted: **KIOXIA KBG40ZNS128G BG4A**. Проверка загрузки с microSD выполнена; загрузка с NVMe **ещё не подтверждена**.

## PCIe: PASS

Выдержка из `dmesg`:

```text
[    2.025041] sunxi-pcie 4800000.pcie: host bridge /soc/pcie@4800000 ranges:
[    2.289205] sunxi-pcie 4800000.pcie: pcie link up success
[    2.297705] sunxi-pcie 4800000.pcie: PCIe speed of Gen2
[    2.308424] sunxi-pcie 4800000.pcie: Current speed Gen0 < target Gen2. Retraining link...
[    2.321833] sunxi-pcie 4800000.pcie: PCIe speed of Gen2
[    2.393701] pci 0000:00:00.0: [16c3:abcd] type 01 class 0x060400 PCIe Root Port
[    2.473819] pci 0000:01:00.0: [1e0f:0001] type 00 class 0x010802 PCIe Endpoint
[    2.493395] pci 0000:01:00.0: 4.000 Gb/s available PCIe bandwidth, limited by 5.0 GT/s PCIe x1 link at 0000:00:00.0 (capable of 31.504 Gb/s with 8.0 GT/s PCIe x4 link)
[    2.561101] sunxi-pcie 4800000.pcie: driver version: 1.2.4
[    2.577971] nvme nvme0: pci function 0000:01:00.0
[    2.582726] nvme 0000:01:00.0: enabling device (0000 -> 0002)
[    2.634382] nvme nvme0: allocated 61 MiB host memory buffer (16 segments).
[    2.816145] nvme nvme0: 8/0/0 default/read/poll queues
```

**Интерпретация:** линк установлен на PCIe Gen2 x1 (5 GT/s); ядро создало NVMe namespace и очереди. Строка `Current speed Gen0 ... Retraining link` присутствует в ходе инициализации, после неё драйвер продолжает работу. Ни скорость последовательного чтения в MB/s, ни долгосрочная стабильность линка этим не доказаны.

```text
/dev/nvme0   character device 247,0
/dev/nvme0n1 block device     259,0
/sys/class/nvme/nvme0 -> ../../devices/platform/soc/4800000.pcie/pci0000:00/0000:00:00.0/0000:01:00.0/nvme/nvme0

/sys/class/block/nvme0n1/size                     = 250069680
/sys/class/block/nvme0n1/queue/logical_block_size = 512
/sys/class/block/nvme0n1/ro                       = 0
```

## NVMe: read-only test PASS

Пользователь запустил:

```sh
dd if=/dev/nvme0n1 of=/dev/null bs=4M count=256
```

Результат:

```text
256+0 records in
256+0 records out
```

Прочитано **1073741824 байт (1 GiB)** без ошибки ввода/вывода. **Не утверждать измеренную скорость**: BusyBox `dd` не вывел время или MB/s. Это лишь однократное успешное последовательное чтение.

## Installer: dry-run PASS (без записи)

На старой сборке изначально отсутствовал `stat`; испытатель **самостоятельно установил его**. После этого:

```text
root@OpenWrt:~# stat -c '%t:%T' /dev/nvme0n1
103:0
root@OpenWrt:~# a5e-install-nvme --check
a5e-nvme-openwrt.img.gz: OK
armbian-u-boot-sunxi-with-spl.bin: OK
IMAGE_BYTES: OK
IMAGE_SHA256: OK
a5e-installer: Board: Radxa Cubie A5E; root: mmcblk1p2 (SD); payload verified (2170552320 bytes)
a5e-installer: SPI eligible: /dev/mtd0 (onboard whole 16 MiB NOR at SPI0 CS0)
a5e-installer: NVMe disk detected: /dev/nvme0n1
a5e-installer: No storage modified.
```

Payload on SD:

| Файл | Данные |
| --- | --- |
| `/opt/a5e-installer/a5e-nvme-openwrt.img.gz` | 16.4 MiB (BusyBox `ls -lh`), распакованный образ **2170552320 B** |
| `/opt/a5e-installer/armbian-u-boot-sunxi-with-spl.bin` | 892.4 KiB (BusyBox `ls -lh`) |
| `/opt/a5e-installer/IMAGE_BYTES` | `2170552320` |
| `/opt/a5e-installer/IMAGE_SHA256` | `caad4a736bf70141e3a8a1464b38c6d48de9a5e45f733c45a424dc3b24db0334` |
| `SHA256SUMS` | Все четыре проверки **OK** |

**Ограничение:** `--check` не подтверждает работоспособность загрузчика в SPI. После этого dry-run испытатель **отдельно выполнил `--install`** (см. раздел ниже), но **`--flash-spi` не запускал**. SPI eligibility не эквивалентна успешному SPI boot.

## Реальная установка на NVMe: PASS (последующий тест 23.12.2026)

**Осторожно:** описанное ниже — исторический лог уже выполненной пользователем **разрушающей записи** SSD, а не приглашение повторять команду. Изменения SPI NOR **не производились**. Аппаратное подтверждение загрузки без microSD ещё отсутствует.

Проверка наличия необходимых утилит на старой системе:

```text
/sbin/parted
/sbin/partprobe
/usr/sbin/resize2fs
/usr/sbin/e2fsck
/usr/sbin/flashcp
```

До установки `/proc/partitions` содержал целый NVMe `nvme0n1`, но не содержал его дочерних разделов; `grep nvme /proc/mounts` не вернул строк.

Пользователь подтвердил уничтожение данных на **`/dev/nvme0n1`** и выполнил:

```text
root@OpenWrt:~# a5e-install-nvme --install /dev/nvme0n1
a5e-nvme-openwrt.img.gz: OK
armbian-u-boot-sunxi-with-spl.bin: OK
IMAGE_BYTES: OK
IMAGE_SHA256: OK
a5e-installer: Board: Radxa Cubie A5E; root: mmcblk1p2 (SD); payload verified (2170552320 bytes)
a5e-installer: TARGET: /dev/nvme0n1 — ALL EXISTING DATA WILL BE ERASED
Type ERASE-nvme0n1 to proceed: ERASE-nvme0n1
0+66128 records in
0+66128 records out
2070+0 records in
2070+0 records out
a5e-installer: SSD image verified byte-for-byte (FAT boot, ext4 root)
a5e-installer: Expanding the unmounted NVMe ext4 root partition...
e2fsck 1.47.4 (6-Mar-2025)
Pass 1: Checking inodes, blocks, and sizes
Pass 2: Checking directory structure
Pass 3: Checking directory connectivity
Pass 4: Checking reference counts
Pass 5: Checking group summary information
Padding at end of inode bitmap is not set. Fix? yes

rootfs: ***** FILE SYSTEM WAS MODIFIED *****
rootfs: 1358/131072 files (0.0% non-contiguous), 23657/524288 blocks
resize2fs 1.47.4 (6-Mar-2025)
Resizing the filesystem on /dev/nvme0n1p2 to 31253078 (4k) blocks.
The filesystem on /dev/nvme0n1p2 is now 31253078 (4k) blocks long.

a5e-installer: NVMe ext4 root expanded.
BYT;
/dev/nvme0n1:250069680s:nvme:512:512:msdos:KBG40ZNS128G BG4A KIOXIA:;
1:2048s:43007s:40960s:fat16::boot, lba;
2:45056s:250069679s:250024624s:ext4::;
a5e-installer: SPI untouched. NVMe-only boot still requires a compatible firmware in SPI.
a5e-installer: Installation complete. Shut down, then remove the microSD before testing NVMe-only boot.
```

### Confirmed

- **NVMe image write PASS**: transfer completed without reported I/O errors.
- **Raw image readback PASS**: installer reported `SSD image verified byte-for-byte`, which is based on SHA256 over the first `2170552320` bytes of the SSD. Raw payload SHA256 in `IMAGE_SHA256`: `caad4a736bf70141e3a8a1464b38c6d48de9a5e45f733c45a424dc3b24db0334`.
- **Filesystem check PASS with repair**: `e2fsck` repaired `Padding at end of inode bitmap is not set` and exited with an accepted code. **Track this as an image-quality issue:** source ext4 image has bitmap padding requiring repair before first use.
- **ext4 expand PASS**: `/dev/nvme0n1p2` extended to `31253078` blocks × `4096` bytes = `128012607488` bytes of filesystem address space (~119.22 GiB), subject to ext4 metadata overhead.
- **Partition table**: MBR/msdos; FAT16 boot partition sectors `2048–43007`, 40960 sectors (20 MiB), and ext4 root sectors `45056–250069679`, 250024624 sectors.
- **NVMe identity**: **KIOXIA KBG40ZNS128G BG4A** (reported by `parted`).
- **SPI NOR untouched**: `--flash-spi` omitted; no SPI write performed.
- **NVMe autonomous boot not yet verified**: requires independent cold boot with microSD removed and log/confirmation of rootfs on NVMe.

### Follow-up tests / release quality

1. Cold boot **without microSD** with UART capture; document if resident SPI bootloader can start this NVMe layout. Keep a working SD card for recovery.
2. On successful boot, capture `/proc/cmdline`, `/proc/self/mountinfo`, `/proc/partitions` and confirm root partition `nvme0n1p2`.
3. Investigate ext4 inode bitmap padding in generated NVMe payload: `e2fsck -fn` on unmounted source before publishing; do not rely on repairing a newly generated image during install.
4. Save verified SPI NOR dump before any later `--flash-spi` experiment.

## SPI NOR readback: FAIL (дополнительный аппаратный тест)

После успешной установки NVMe пользователь попытался создать резервную копию штатной NOR на работающей microSD:

```text
root@OpenWrt:~# dd if=/dev/mtd0 of=/root/cubie-a5e-spi-original.bin bs=1M count=16
dd: /dev/mtd0: I/O error
root@OpenWrt:~# wc -c /root/cubie-a5e-spi-original.bin
0 /root/cubie-a5e-spi-original.bin
root@OpenWrt:~# sha256sum /root/cubie-a5e-spi-original.bin
e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  /root/cubie-a5e-spi-original.bin
```

### Уточнение по аппаратной диагностике DMA

Второй журнал после перезагрузки уточнил причину сбоя. Характерный вывод ядра:

```text
[   30.332612] sun6i-dma 3002000.dma-controller: swiotlb buffer is full (sz: 1048576 bytes), total 32768 (slots), used 1 (slots)
[   30.343987] spi_master spi0: noqueue transfer failed
```

Сравнительные пробы **только чтения**:

```text
dd if=/dev/mtd0 of=/root/cubie-a5e-spi-original.bin bs=1M count=16
# dd: /dev/mtd0: I/O error; 0 bytes written
dd if=/dev/mtd0 of=/tmp/spi-test-mtd.bin bs=4096 count=1
# 1+0 records in; 1+0 records out; 4096 bytes
dd if=/dev/mtdblock0 of=/tmp/spi-test-block.bin bs=4096 count=1
# 1+0 records in; 1+0 records out; 4096 bytes
```

`/proc/mtd`: `mtd0: 01000000 00010000 "spi0.0"` (16 MiB, erase block 64 KiB). `/dev/mtd0` character major:minor `90:0`; `/dev/mtdblock0` block `31:0`.

**Диагноз с высокой вероятностью:** переполнение SWIOTLB при попытке передачи 1 МиБ через SPI DMA. Проба 4096 B успешно прочиталась из обоих интерфейсов. Это **не подтверждает** пока возможность прочитать *все* 16 МиБ без ошибок. Провести полный read-only дамп `dd bs=4096 count=4096`, проверить точный размер 16777216, получить SHA256 и по возможности повторный полный дамп с совпадающим хешем, затем скопировать на ПК.

**Исправление в рабочей ветке:** `files/usr/sbin/a5e-install-nvme` переведён с `dd bs=1M count=16` на `dd bs=4096 count=4096` для *резервного чтения* SPI, без изменения алгоритма её прошивки. Работу `flashcp` и успешное резервное копирование целиком на оборудовании **ещё не подтверждали**.

Отдельно отмечено: BusyBox `ash` не разворачивает выражение `{name,type,size,erasesize,writesize}` как Bash; команда `cat /sys/class/mtd/mtd0/{...}` в аппаратном логе ошибочна по синтаксису и **не является доказательством отсутствия sysfs-атрибутов**. Читать их циклом по именам.

**BLOCKER:** это хеш пустого файла; **резервная копия SPI не создана**, причина I/O error пока не установлена. Нельзя прошивать NOR до успешного полного чтения, проверки содержимого и наличия плана восстановления. Ранее `a5e-install-nvme --check` сообщил `SPI eligible: /dev/mtd0`, но он проверяет лишь идентичность устройства, наличие `flashcp` и размер NOR, а **не делает пробное чтение флеш-памяти**. Добавить безопасную проверку читаемости и диагностику через `dmesg` в отдельную задачу; не пытаться обходить предохранитель.

Следующая диагностическая серия: `cat /proc/mtd`, sysfs `mtd0/{name,type,size,erasesize,writesize}`, SPI/NOR/MTD сообщения `dmesg`, чтение **первых 4096 B** через `/dev/mtd0` и `/dev/mtdblock0` без записи; сравнить результаты. Отчёт о её выполнении пока не получен.

## Обнаруженные проблемы и технический долг

1. **BLOCKER старого образа:** `a5e-install-nvme --check` вызывал `stat`, но утилиты не было в прошивке. Испытатель вручную установил `stat` и получил PASS. Новый официальный image profile использует `config/diffconfig.official-aic8800` + `config/diffconfig.official-a5e-nvme-installer`; убедиться, что `coreutils-stat=y` есть в разрешённой конфигурации, манифесте и **корневой ФС** именно официального образа.
2. **Нет диагностики в старом образе:** `lspci`, `nvme` (`nvme-cli`), `lsblk` недоступны на устройстве. `lspci` предусмотрен в новом профиле через `pciutils=y`, но это ещё не аппаратное подтверждение нового образа. Проверить включение `nvme-cli` и `lsblk` по реальным зависимостям.
3. **Watchdog timeout mismatch:** `sunxi-wdt ... Watchdog enabled (timeout=16 sec, nowayout=0)`; при этом `init` и `procd` пытаются выставить 30 s:
   ```text
   [    3.029695] init: WDT failed to set timeout 30s: Invalid argument
   [   10.829656] procd: WDT failed to set timeout 30s: Invalid argument
   ```
   Нужна проверка допустимых таймаутов драйвера и согласование procd/kernel. **Не считать это доказанным отказом watchdog**.
4. **Root password unset:** необходимо задать `passwd` для безопасного удалённого тестирования.
5. **Proxy APK:** на старом образе `wget -Y on` скачивает 27135-байтный `packages.adb` по HTTP-прокси `192.168.1.204:10880` с SHA256 `92a81069e457387921067a4c1d5a4d973597658c9d6d659c004f36178254a2ae`, но `apk update` возвращает I/O error. Патчи `libuclient`/APK в новой ветке предусмотрены, успешная сборка и эксплуатационная проверка пока не зафиксированы.
6. **Не проверены:** скорость в MB/s, SMART/температура SSD, PCIe recovery под нагрузкой, автономная NVMe-загрузка без microSD, SPI прошивка/восстановление, стабильность после холодных стартов, совместимость M.2 модемов. Установка NVMe, readback и расширение ext4 **позднее подтверждены** (см. ниже).

## Рекомендованные следующие тесты

Проводить последовательно и документировать команду, полный вывод и модель накопителя:

1. На работающем SD проверить `parted`, `partprobe`, `resize2fs`, `e2fsck`, модель/SMART SSD (при наличии `nvme-cli`), а также сделать backup SPI NOR **только чтением**.
2. Измерить скорость без файлового кеша/с отметкой времени; повторить чтение и проверить `dmesg` на PCIe/AER/NVMe errors.
3. **Выполнено 23.12.2026:** после подтверждения полного стирания пользователь выполнил `a5e-install-nvme --install /dev/nvme0n1` **без** `--flash-spi`; проверка SHA readback и расширение rootfs прошли успешно (лог ниже).
4. Прежде чем изменять SPI, сохранить и проверить полный дамп NOR и иметь восстановление FEL/UART; затем отдельным испытанием проверить NVMe boot без microSD.
5. Для новой ветки: проверить отсутствие `missing utility`, `apk update` и `apk add` через реальный HTTP/mixed proxy, MHI/USB modem, governor/CPU, watchdog, HDMI tty.

## Воспроизводимые команды (только чтение)

```sh
cat /proc/device-tree/model; uname -a
cat /proc/partitions
stat -c '%t:%T' /dev/nvme0n1
cat /sys/class/block/nvme0n1/{size,queue/logical_block_size,ro}
dmesg | grep -Ei 'pcie|pci |nvme|link up|link down|aer|timeout|reset' | tail -100
a5e-install-nvme --check
```

**Внимание:** этот отчёт не относится к приглашению `root@OPIZ3` из предыдущего, ошибочного терминального запуска; здесь приведены только данные с `root@OpenWrt`, чья модель DT подтверждена как `Radxa Cubie A5E`.

### Повторный аппаратный тест: полный дамп SPI NOR получен (PASS)

После отказа чтения с `bs=1M` пользователь выполнил **полное последовательное чтение** `/dev/mtd0` блоками по 4096 B:

```text
root@OpenWrt:~# rm -f /root/cubie-a5e-spi-original.bin
root@OpenWrt:~# dd if=/dev/mtd0 of=/root/cubie-a5e-spi-original.bin bs=4096 count=4096
4096+0 records in
4096+0 records out
root@OpenWrt:~# wc -c /root/cubie-a5e-spi-original.bin
16777216 /root/cubie-a5e-spi-original.bin
root@OpenWrt:~# sha256sum /root/cubie-a5e-spi-original.bin
dffab0dd410657cb30c7b2fd7f2586a4792e8472e58882b3532581f8111a646d  /root/cubie-a5e-spi-original.bin
```

**Результат:** весь 16-МиБ чип читается через MTD character device при размере транзакции 4 КиБ. Хеш исходной резервной копии зафиксирован; **повторное независимое чтение и сравнение двух дампов пока не предоставлено**. Дамп находится на microSD, его необходимо сохранить на внешний компьютер до любых экспериментов с SPI.

**Остаточные риски:** способность `flashcp` записывать NOR, корректность бинарного загрузчика в SPI и автономная загрузка NVMe не проверялись. Не прошивать SPI до второй полной проверки копии и подтверждения процедуры восстановления FEL/UART.


## Проверка загруженного 16-МиБ дампа вне роутера

Загруженный пользователем файл `cubie-a5e-spi-original.bin` (16 777 216 B) проанализирован побайтово:

- SHA256 точно совпал с натурным логом: `dffab0dd410657cb30c7b2fd7f2586a4792e8472e58882b3532581f8111a646d`.
- **Все 16 777 216 байт равны `0xff`** (проверено; SHA256 такого же объёма одних `0xff` идентичен).
- У образа отсутствуют сигнатура `eGON.BT0`, `U-Boot` и другая полезная загрузочная информация.

**Вывод:** исходная SPI NOR была пустой/стёртой на момент дампа. Это объясняет отсутствие автономного старта после удаления microSD; проблема *не доказывает* ошибку на NVMe-накопителе. Из работающего образа microSD можно установить SPI-совместимый SPL/U-Boot; ранний старт с A527 и запуск `boot.scr` с NVMe остаются экспериментальными до холодной загрузки без SD.

**Реализация следующего теста:** отдельный `a5e-flash-spi-nvme --check|--flash` в `files/usr/sbin` и пакете `a5e-nvme-installer`, с криптографической привязкой к U-Boot данного CI, проверкой наличия NVMe FAT16+ext4, двойным независимым 4-КиБ чтением всей NOR, сравнением backup, отдельным подтверждением копирования backup вне устройства и отдельным подтверждением записи SPI. Используется стандартный BusyBox `flashcp` с собственным verify; **SSD не перезаписывается**. Результат его работы на оборудовании пока не получен. Не путать успешный readback SPI с доказанной загрузкой.


## SPI-only flasher: аппаратный `--check` PASS (следующий тест)

Испытатель скачал исправленную версию `a5e-flash-spi-nvme` непосредственно с SHA коммита `4bf83ff1c068112fe553a05bab01c9bf7b15b958`, так как загрузка по имени ветки отдавала предыдущую версию скрипта (5010 B). Версия по точному SHA имеет **6390 B**. `sh -n` завершился успешно.

```text
root@OpenWrt:~# sh /root/a5e-flash-spi-nvme --check
a5e-spi: Using U-Boot SHA256/size pinned by the installed staging-SD installer.
a5e-nvme-openwrt.img.gz: OK
armbian-u-boot-sunxi-with-spl.bin: OK
IMAGE_BYTES: OK
IMAGE_SHA256: OK
a5e-installer: Board: Radxa Cubie A5E; root: mmcblk0p2 (SD); payload verified (2170552320 bytes)
a5e-installer: SPI eligible: /dev/mtd0 (onboard whole 16 MiB NOR at SPI0 CS0)
a5e-installer: NVMe disk detected: /dev/nvme0n1
a5e-installer: No storage modified.
a5e-spi: Pinned SPI loader verified: 913793 bytes, SHA256 b1166d74778f805cc6297514b162e9dc6dbba3be5a70616eadcd003eed51dc9c
a5e-spi: NVMe layout verified; no NVMe writes will be performed.
a5e-spi: CHECK PASS. SPI untouched.
```

**Результат:** идентификация железа, сверка конкретного SPL/U-Boot с установленным прежним staging-installer, хеши комплекта и MBR/FAT16/ext4 NVMe прошли проверку. На новом запуске SD нумеруется `mmcblk0p2` (в другом запуске была `mmcblk1p2`); установщик допускает оба варианта, фиксируя фактический. **SPI и NVMe не изменялись.**

**Блокер окончательного заключения:** `--flash` ещё не испытывался; сам U-Boot в SPI не стартовал и независимая NVMe-only загрузка не подтверждена. Перед прошивкой обеспечить external backup и рабочий путь FEL; использовать только согласованный SPL `913793` B SHA `b1166d...` для текущего набора.

## Автономная загрузка SPI → NVMe без microSD: PASS (сообщение испытателя, 23.12.2026)

**Натурный результат:** испытатель сообщил: **«загрузился без microsd!»**, после предыдущего успешного `a5e-flash-spi-nvme --check` и подготовки SPI/NVMe. Плата стартовала при **физически извлечённой microSD**. Следовательно, независимый старт без SD подтверждён сообщением владельца устройства.

**Что пока не прислано:** лог вызова `--flash` с результатом `flashcp`/readback, `/proc/cmdline`, `/proc/mounts` или `findmnt`, логи холодного старта и данные многократных reboot/power-cycle. Поэтому фиксировать **NVMe-only boot PASS (user reported)**, но не заявлять независимо проверенные bootargs, root PARTUUID, временные показатели загрузки, SPI write/readback status или устойчивость нескольких cold boots.

Рекомендуемая завершающая диагностика без microSD:

```sh
cat /proc/device-tree/model
uname -a
cat /proc/cmdline
cat /proc/mounts | grep ' / '
cat /proc/partitions
parted -m -s /dev/nvme0n1 unit s print
dmesg | grep -Ei 'pcie|nvme|spi|VFS: Mounted root' | tail -50
```

**Релизный gate:** получить лог выше, затем повторить холодный старт без microSD (минимум 3 раза), проверить reboot, Ethernet, Wi-Fi, NVMe и длительную нагрузку. Не забывать отдельный дефект HDMI-консоли и проблему watchdog 16/30 секунд.

## Подтверждение фактического NVMe rootfs по полному журналу (23.12.2026)

После автономного старта **без установленной microSD** получены `/proc/cmdline`, `/proc/partitions`, `parted`, `dmesg` и два полных журнала консоли (`Pasted text(10).txt` и `Pasted text (2).txt`; исходные журналы содержат сведения о локальной сети и поэтому не публикуются дословно).

```text
Machine model: Radxa Cubie A5E
Linux version 6.18.68
OpenWrt SNAPSHOT r0-91bd90f
Kernel command line: console=ttyS0,115200 root=PARTUUID=f1b7454d-02 rootwait fw_devlink=rpm

[    2.179090] sunxi-pcie 4800000.pcie: pcie is already link up
[    2.185454] sunxi-pcie 4800000.pcie: PCIe speed of Gen2
[    2.453171] pci 0000:01:00.0: 4.000 Gb/s available PCIe bandwidth, limited by 5.0 GT/s PCIe x1 link
[    2.741048] nvme nvme0: 8/0/0 default/read/poll queues
[    2.749634]  nvme0n1: p1 p2
[    2.761687] EXT4-fs (nvme0n1p2): mounted filesystem ff313567-e9f1-5a5d-9895-3ba130b4a864 ro with ordered data mode.
[    2.774086] VFS: Mounted root (ext4 filesystem) readonly on device 259:2.
[   10.410809] EXT4-fs (nvme0n1p2): re-mounted ff313567-e9f1-5a5d-9895-3ba130b4a864 r/w.
```

`/proc/partitions` содержит только `mtdblock0` (16384 КиБ), `nvme0n1` (125034840 КиБ), `nvme0n1p1` (20480 КиБ), `nvme0n1p2` (125012312 КиБ); MMC block device в списке **отсутствует**. `parted -m` определил KIOXIA `KBG40ZNS128G BG4A`, таблицу `msdos`, FAT16 `2048s–43007s` и ext4 `45056s–250069679s`. `findmnt` отсутствует в текущем образе, но это не препятствует доказательству корневого NVMe по строке `VFS: Mounted root ... 259:2` и `EXT4-fs (nvme0n1p2)`.

**Вывод: SPI → U-Boot → PCIe Gen2 x1 → NVMe → OpenWrt ext4 R/W подтверждено аппаратным логом, не только сообщением испытателя.** Важная деталь: `pcie is already link up` означает, что при входе в драйвер Linux соединение уже поднято; это согласуется с ранней инициализацией PCIe, но не является отдельным UART-доказательством каждого шага U-Boot. Фактическая загрузка без SD совместно с установленным SPI загрузчиком подтверждена.

### Нерешённые замечания из полного лога

- `sunxi-wdt`: исходный timeout 16 с; `init` при ~2.86 с и `procd` при ~10.62 с возвращают `Invalid argument` при попытке установить 30 с. Не связано с отказом NVMe, но требует исправления.
- AIC8800 выдаёт `CAUTION: USING PERMISSIVE CUSTOM REGULATORY RULES`; разбираться с регуляторными настройками отдельно.
- `findmnt` не установлен; для следующего набора диагностических пакетов предусмотреть пакет, поставляющий его, либо документировать эквивалент через `/proc/mounts`.
- Banner сообщает, что пароль root не задан. На устройстве с доступным SSH задать `passwd`.
- Повторяемость нескольких холодных стартов, reboot, длительные NVMe I/O и HDMI tty ещё не проверены.

## Нестабильность загрузки и периодические сбросы — расследование открыто

**Уточнение хронологии от испытателя:** периодические предполагаемые reset'ы, повторные попытки загрузки microSD и гашение Ethernet наблюдались **ЕЩЁ ДО прошивки SPI**. После установки SPI загрузчика **новые сбросы пока не наблюдались**. Пользователь рассматривает Wi-Fi AIC8800/SDIO старого microSD-образа как возможный фактор. Само гашение Ethernet не доказывает перезапуск SoC.

В ранее представленном полном журнале **одного успешного старта** имеются события `eth0: Link is Up` при `[8.239933]` и `eth0: Link is Down` при `[10.587824]`, причём ранее уже смонтирована ext4 root на `nvme0n1p2` `r/w` при `[10.410809]`. Следовательно, **не всякое гашение индикатора Ethernet означает reset SoC**: часть может приходиться на программную сетевую переинициализацию OpenWrt.

Подтверждённое расхождение watchdog:
```text
sunxi-wdt 2050000.watchdog: Watchdog enabled (timeout=16 sec, nowayout=0)
init: WDT failed to set timeout 30s: Invalid argument
procd: WDT failed to set timeout 30s: Invalid argument
```
Причинная связь WDT с аппаратными reset'ами пока **не доказана**.

### Необходимые работы

- [ ] Разделить реальные reset'ы (uptime сбрасывается) от `eth0` link flaps (uptime монотонен); проверить `/sys/class/watchdog/watchdog0/{identity,timeout,timeleft,bootstatus}` и `dmesg`.
- [ ] Сверить питание и нагрузку NVMe/PCIe/Wi-Fi: тест на рекомендованном БП и кабеле, не перепрошивая носители.
- [ ] Проверить U-Boot SPI и microSD при старте: SPL/DRAM, порядок поиска носителей, повторные попытки загрузки, различия при SD вставленной/извлечённой.
- [ ] Проверить драйвер `sunxi-wdt` и допустимые таймауты OpenWrt `procd`, исправить несогласование 16/30 секунд в новой сборке; не отключать WDT вслепую.
- [ ] Диагностика без UART: uptime, watchdog bootstatus, persistent pstore/ramoops (только если есть подходящая зарезервированная RAM), userspace network logging; HDMI tty — отдельный блокер.
- [ ] Проверить повторяемость cold boot/reboot для SPI+NVMe и microSD, задокументировать число успешных запусков и случаи нестарта.

Релизный статус: **SPI+NVMe boot proven once, boot reliability NOT VALIDATED**. Не считать релиз стабильным до устранения подтверждённых непредвиденных reset'ов.

### Гипотеза Wi-Fi/SDIO и безопасное A/B испытание

На microSD-образе была включена загрузка AIC8800; ранее отмечались SDIO `-110` при инициализации микропрограммы. Это кандидат на загрузочную нестабильность, но **не подтверждённая причина reset**. В подтверждённом старте с NVMe `eth0 Link is Down` зафиксирован на 10.587824 s, а AIC8800 начал загружаться в 11.5 s, то есть **позднее этого события**. Разрыв связи может быть штатной сетевой переинициализацией.

Для чистого A/B теста на **microSD**: при гарантированном Ethernet доступе сохранить `/etc/config/wireless`, временно отключить Wi-Fi через `uci set wireless.radio0.disabled='1'; uci commit wireless` (учитывать `radio1` и другие секции) и выполнить несколько холодных стартов без изменения SPI/ядра. Затем восстановить конфигурацию и повторить. Отключение UCI Wi-Fi **не предотвращает автозагрузку модуля AIC8800 и SDIO инициализацию**; если проблема сохраняется, отдельно тестировать модульный старт, но не удалять модули с работающей системы вслепую.

Ещё одна открытая задача — постоянный журнал ядра для ext4 rootfs. Сервис `a5e-bootlog` включён **в следующую сборку** и пишет ограниченные журналы `/root/a5e-bootlogs`, но он **не способен записать ошибки SPL/U-Boot или внезапный аппаратный сброс до монтирования rootfs**, а записи перед потерей питания могут не успеть сброситься на SSD.

### Постоянный полный syslog для расследования reset

Натурно проверена работа исходной службы `a5e-bootlog` на ext4 NVMe: `logread -f -e kernel` действительно сохранял тестовое `kern.info kernel: A5E-KERNEL-LOG-TEST` в `/root/a5e-bootlogs/current.log`, `procd` показывал `running`. **Ограничение выявлено:** фильтр `-e kernel` не сохранял сообщения `procd`, `netifd`, `hostapd` и прочие события пользователей; это не подходит для поиска первопричины.

Исправление `6b7eef939cfeb409bc87372e1749dbcc4d064500`: новый `logread -f` сохраняет полный system log на ext4 NVMe (в том числе `kern`), в начале файла снимок `dmesg`; лимит 16 МиБ на файл. Повторный запуск службы без reboot больше не должен перемещать `current.log` в `previous-1.log`, поскольку проверяется kernel `boot_id`. **Обновлённая версия ещё не испытана на аппаратуре.** Сохраняемые syslog могут содержать локальные IP, идентификаторы устройств и другую чувствительную информацию: не публиковать дампы без просмотра.

Непосредственно после непредвиденного отключения питания последние данные могут быть утрачены из-за кеша записи; до запуска Linux и монтирования ext4 события U-Boot/SPL не фиксируются. Для надёжного анализа pre-reset остаются желательны UART, pstore/ramoops и/или удалённый syslog.

### Проверка полного syslog на устройстве (PASS)

Тестер загрузил `a5e-bootlog` из фикса `c45ed3c1992ea4ab768ed3b77ad4ba0cb3af8f6f` (2710 байт), подтвердил `sh -n`, перезапустил службу и отправил тестовую строку через `logger -t A5E-DIAG "FULL-SYSLOG-TEST"`.

```text
Tue Dec 22 10:17:52 2026 user.notice A5E-DIAG: FULL-SYSLOG-TEST
/etc/init.d/a5e-bootlog status
running
```

**PASS:** нефильтрованный `logread -f` пишет не только сообщения ядра, но и `user.notice` в persistent `/root/a5e-bootlogs/current.log` на NVMe. Ротация на `previous-N.log` при последующей перезагрузке **пока не испытана**; запись последних событий до внезапного аппаратного сброса не гарантирована из-за буферизации и периода до монтирования rootfs. Известная проблема наблюдаемых предполагаемых ресетов относилась к **периоду до прошивки SPI**; на SPI новых ресетов тестер пока не зафиксировал.
