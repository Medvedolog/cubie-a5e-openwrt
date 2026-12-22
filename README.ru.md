# OpenWrt для Radxa Cubie A5E (Allwinner A527) со встроенным Wi-Fi

**[English version](README.md)**

Сборки OpenWrt для Radxa Cubie A5E (Allwinner A527) со встроенным Wi-Fi AIC8800D80 (SDIO).
Это образы проекта, а не официальные образы OpenWrt.

**[Скачать r7 для microSD](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-main-20261222-aic8800-sd-192d1921-51139149622-1)** · **[Отдельный тестовый установщик NVMe](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-r38527-nvme-installer-f49ef608-45340647472-1)** · [Предыдущие SD-образы r6](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-test)

> **Статус r7 (22.12.2026):** сборка и проверки CI прошли, испытаний этого образа на плате ещё нет. На более ранней сборке Cubie A5E V1.1 / Micron 4 ГБ загрузилась с ext4 microSD, но AIC8800D80 на части холодных стартов выдавал SDIO `-110`. Это не подтверждает стабильный Wi-Fi, все ревизии или автономную загрузку с NVMe. См. [полевой журнал Wi-Fi](docs/AIC8800-SDIO-WIFI.ru.md).

## Почему сборка из исходников

r7 собран из зафиксированного коммита OpenWrt main `91bd90fd9115` с патчами проекта, AIC8800 SDIO и дополненным U-Boot. Старые образы r6 собирались по другой схеме на базе [OpenWrt PR #23296](https://github.com/openwrt/openwrt/pull/23296). Детали каждой сборки указаны на странице её релиза.

Для r7 используйте [подписанный APK-фид именно этой сборки](https://raw.githubusercontent.com/Medvedolog/cubie-a5e-openwrt/apk-feed/cubie-a5e-pkgs-192d1921cd45-51139149622-1/packages.adb) и её ImageBuilder из релиза. Не смешивайте kmod с другими образами и rolling snapshot.

## Статус

Полевые наблюдения ниже относятся к более ранним сборкам, не к r7.

| Функция | Статус |
|---|---|
| Образ собирается в CI | да; структурные проверки CI проходят, не заменяют тесты платы |
| Загрузка с microSD | **подтверждена:** ext4 rootfs на Micron 4 ГБ, remount rw |
| eth0 (LAN, 192.168.1.1) / eth1 (WAN, DHCP) | конфигурация задана; оба физических порта отдельно не верифицированы |
| Wi-Fi точка доступа / клиент, 2,4 ГГц | не проверено |
| Wi-Fi 5 ГГц / AIC8800D80 | **частично:** SDIO/firmware/PHY на удачном старте; на другом старте `-110`; клиент/AP/DHCP не проверены |
| Порты USB 2.0 | не проверено |
| USB 3.0 SuperSpeed | в этом образе нет (см. ниже) |
| M.2 NVMe | не проверено |
| reboot / выключение / sysupgrade | не проверено |

**Ревизии платы и память.** Владельцы сообщают, что mainline U-Boot
грузит не все ревизии: параметры DRAM зависят от чипов памяти. В прежних образах r6
добавлен запасной набор параметров и по образу на каждый
известный профиль памяти (`dram-universal`, `dram-micron-4g-m6`, …); если
плата всё равно не стартует, нужен лог с UART (см.
[docs/COMMUNITY-FINDINGS.md](docs/COMMUNITY-FINDINGS.md#1-boot-dram-parameters-depend-on-the-board-revision)).

**USB 3.0 или NVMe.** В A527 одна combo-PHY на слот M.2 и порт USB 3.0
(аппаратное ограничение). Этот образ отдаёт её PCIe (M.2 NVMe), как
BSP Radxa по умолчанию; порты USB-A работают как USB 2.0. Вариант с USB3
запланирован ([PORTING-NOTES §4](docs/PORTING-NOTES.md#4-usb-what-works-and-what-does-not)).

## Скачать

| Вариант | Какой файл брать |
|---|---|
| [r7 для microSD](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-main-20261222-aic8800-sd-192d1921-51139149622-1) | Для первой проверки запишите `cubie-a5e-main-20261222-aic8800-ext4-sdcard.img.gz` на запасную карту. В релизе есть и squashfs. Не используйте эти образы для sysupgrade, SPI, eMMC или NVMe. |
| [NVMe-установщик r38527](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-r38527-nvme-installer-f49ef608-45340647472-1) | Отдельный эксперимент для Cubie A5E с 4 ГиБ ОЗУ: стартовый файл `a5e-hybrid-microsd-installer.img.gz`. Не проверен на плате; запись стирает целевой SSD. Перед установкой прочтите ограничения и начните с диагностики из описания релиза. Загрузка с NVMe без microSD не подтверждена. |
| [Старые SD-образы r6](https://github.com/Medvedolog/cubie-a5e-openwrt/releases/tag/cubie-a5e-test) | Запасной набор для сравнения: `dram-universal` и `dram-micron-4g-m6`. Это не r7 и не NVMe-установщик. |

Перед записью сверяйте контрольные суммы из выбранного релиза. Для r7 укажите в отчёте ревизию платы, объём и тип памяти, результат холодного старта и работу Wi-Fi.

## Устройство репозитория

| Путь | Что |
|---|---|
| `target/`, `package/` | файлы, добавляемые в дерево OpenWrt: последовательность включения Wi-Fi (DTS), запасной набор DRAM в U-Boot, пакет `aic8800` |
| `patches/openwrt/` | изменения файлов дерева OpenWrt (возможность PCI у подцели) |
| `config/diffconfig` | конфигурация сборки |
| `scripts/check-image.py` | проверки собранного образа (DTB в FIT, rootfs, конфиг ядра) |
| `.github/workflows/build.yml` | прежняя схема сборки r6: PR #23296, наши файлы, `make`, проверки |
| `docs/` | [журнал AIC8800/SDIO](docs/AIC8800-SDIO-WIFI.ru.md), [ручной recovery](docs/AIC8800-RECOVERY.ru.md), [план испытаний](docs/TEST-PLAN.md), [заметки о портировании](docs/PORTING-NOTES.md), [находки сообщества](docs/COMMUNITY-FINDINGS.md), [сборка на GitHub](docs/GITHUB-ACTIONS-GUIDE.ru.md) |

Сборка идёт на раннерах GitHub или на своём (self-hosted) раннере —
параметр `runner` при ручном запуске. Пакеты подписываются секретом
репозитория `APK_SIGN_KEY` (закрытый EC-ключ P-256); без него используется
одноразовый ключ и ничего не публикуется.

## Что уже выяснено про Wi-Fi

- Физический контроллер microSD — `4020000.mmc`, AIC8800 — `4021000.mmc`. Имена `mmc0/mmc1` меняются между загрузками; по ним нельзя выбирать устройство для сброса.
- На успешном старте скорость SDIO AIC8800 составила **33,33 МГц**, несмотря на ограничение DTS 35 МГц; принудительные 150 МГц в драйвере отключены.
- MAC встроенного Wi-Fi `fc:23:cd:03:8e:78` **не менялся на проверенных перезагрузках**. UCI-привязка по MAC и удаление старых дубликатов `radioX` реализованы на тестовой ветке; испытание исправленного образа продолжается.
- Добавлен **ручной** `aic8800-recover --check/--run` по образцу нашего OPIZ3. Переподключает только `4021000.mmc`, но на железе пока не испытан. Запускать `--run` только с UART/проводной связью, не через Wi-Fi.
- Причина firmware timeout `-110` ещё не установлена. Следующие отдельные опыты: 25 МГц SDIO, BLDO1, `mmc-pwrseq` и MMC recovery.

См. [анализ и сравнение с OPIZ3, ImmortalWrt, Armbian](docs/AIC8800-SDIO-WIFI.ru.md), [инструкцию recovery](docs/AIC8800-RECOVERY.ru.md) и [план тестов](docs/TEST-PLAN.md).

## План

Полный план с задачами и статусом: [docs/ROADMAP.md](docs/ROADMAP.md) (по-английски).

1. Первый образ, который собирается, — готов (пререлиз `cubie-a5e-test`).
2. Первая загрузка на железе: оба Ethernet, USB, NVMe, перезагрузка,
   sysupgrade.
3. Wi-Fi: точка доступа и клиент, 2,4 и 5 ГГц, WPA2/WPA3, холодный старт.
4. Поддерживать ImageBuilder и привязанный к каждой сборке подписанный APK-фид; для r7 они уже опубликованы.

## Благодарности

- [OpenWrt](https://openwrt.org) и мейнтейнер sunxi Zoltan Herpai за
  поддержку A527/T527, на которой основана сборка.
- [ImmortalWrt](https://github.com/immortalwrt/immortalwrt): пакет
  `aic8800` и первая поддержка A527/Cubie A5E.
- [Radxa](https://github.com/radxa): плата, BSP и
  [radxa-pkg/aic8800](https://github.com/radxa-pkg/aic8800).
- Разработчики поддержки Allwinner sun55i (A523/A527/T527) в mainline Linux.

## Лицензия

GPL-2.0 ([LICENSE](LICENSE)). Файлы из других проектов сохраняют своих
авторов и лицензии.
