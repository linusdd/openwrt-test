# OpenWrt für die FRITZ!Box 7510

Dieses Repository enthält ein OpenWrt-Image für die AVM FRITZ!Box 7510 und den Patch, mit dem es gebaut wurde.

Die 7510 verwendet denselben SoC wie die bereits unterstützte FRITZ!Box 4050: Qualcomm IPQ5018, 512 MiB RAM, 128 MiB SPI-NAND. Die 7530/7520-Images passen nicht, weil diese Geräte IPQ4019 und 32-Bit-ARM verwenden.

## Images

| Datei | Zweck |
| --- | --- |
| `firmware/openwrt-qualcommax-ipq50xx-avm_fritzbox-7510-initramfs-uImage.itb` | RAM-Boot über EVA |
| `firmware/openwrt-qualcommax-ipq50xx-avm_fritzbox-7510-squashfs-sysupgrade.bin` | Installation in den NAND |

Prüfsummen stehen in `firmware/SHA256SUMS`.

Gebaut gegen OpenWrt `1e7005674ee9c266bdf60dc05e3ecbd083845e27` (Snapshot, Kernel 6.18.68). Das installierte System enthält LuCI. Das RAM-Image enthält nur das Installationssystem mit SSH, damit das Kernel-FIT unter der 8-MiB-Grenze der 7510 bleibt.

Ein Image deckt beide bekannten Hardware-Unterrevisionen ab. EVA wählt die FIT-Konfiguration:

- `maple_HW271_config_0` und `maple_HW271_config_1`: Unterrevision 0, Connect/WPS-LED an GPIO 43
- `maple_HW271_config_2`: Unterrevision 2, Connect/WPS-LED an GPIO 39

## Was läuft

Die folgenden Punkte beschreiben das gebaute Geräteprofil. Der RAM-Start auf der Box selbst ist in dieser Umgebung nicht bestätigt. Im RAM-Image ist kein WLAN enthalten. WLAN kommt erst mit dem installierten System.

- seriell 115200
- der eine Gigabit-LAN-Port über den internen IPQ5018-PHY
- 2,4-GHz-WLAN über ath11k, Board-Daten aus der FRITZ!OS-Firmware 08.51 (`bdwlan_HW271_1.b23`)
- Kalibrierung und WLAN-MAC aus der Urlader-Partition
- USB 2.0, Tasten, LEDs

## Was nicht läuft

- DSL-Modem (MaxLinear VRX518). Der LAN-Port ist deshalb als LAN eingerichtet, nicht als WAN. Internetzugang geht über ein vorgeschaltetes Modem oder einen anderen Router.
- DECT
- analoger Telefonanschluss

## Installation

Die Images sind gebaut und strukturell geprüft. Auf der Hardware selbst wurden sie in dieser Umgebung nicht gestartet.

Die Meldung `200 Media sent to MEDIA_SDRAM` heißt nur, dass der Upload fertig ist. Danach muss die Box OpenWrt starten. Das vorherige RAM-Image lag als zusätzlicher AVM-Container vor und war mit LuCI größer als 8 MiB. Nach dem Upload startete die Box wieder FRITZ!OS. Das aktuelle RAM-Image ist das Kernel-FIT selbst, ohne diesen Container, und bleibt unter 8 MiB.

Vorher die FRITZ!Box-Daten sichern. Die AVM-Recovery bleibt der Rückweg: [https://fritz.com/en/pages/recover](https://fritz.com/en/pages/recover).

1. PC per Kabel an den LAN-Port, Adresse `192.168.178.2/24`. Die Box bleibt zunächst aus.
2. Das Skript starten. Es wartet auf den Bootloader:

```bash
./scripts/eva_ramboot.py --ramsize 0x20000000 --ramstart 0x40000000 \
  192.168.178.1 \
  firmware/openwrt-qualcommax-ipq50xx-avm_fritzbox-7510-initramfs-uImage.itb
```

3. Die FRITZ!Box einschalten. Der Zeitpunkt danach ist egal, das Skript verbindet sich selbst, sobald der Bootloader antwortet.

4. Wenn nur die Power-LED dauerhaft leuchtet, den PC auf `192.168.1.2/24` stellen. Im RAM-Image ist LuCI nicht enthalten. Per SSH anmelden, das Passwort ist leer:

```bash
ssh root@192.168.1.1
```

5. Das Installationsimage auf die Box kopieren und einspielen:

```bash
scp firmware/openwrt-qualcommax-ipq50xx-avm_fritzbox-7510-squashfs-sysupgrade.bin \
  root@192.168.1.1:/tmp/
ssh root@192.168.1.1 sysupgrade -n /tmp/openwrt-qualcommax-ipq50xx-avm_fritzbox-7510-squashfs-sysupgrade.bin
```

Danach ist LuCI unter `http://192.168.1.1` erreichbar. WLAN und die übrigen Pakete gehören zu diesem installierten System.

Der Initramfs-Kernel schreibt den von EVA beschädigten Device-Tree-Header vor dem Start zurück. Ohne diese Korrektur bleibt der Kernel stehen, bevor die serielle Konsole etwas ausgibt.

## Neu bauen

```bash
./scripts/build.sh
```

Der Bau braucht die üblichen OpenWrt-Hostpakete, etwa 30 GiB Plattenplatz und einen C-Compiler mit passendem `libstdc++`. Ein eigenes `OPENWRT_DIR` wird nur mit `OPENWRT_RESET=1` zurückgesetzt.

## Herkunft

Gerätebaum, Flash-Aufteilung, LED- und Tasten-GPIOs sowie die FIT-Namen stammen aus der OEM-Firmware 08.51 und aus dem Gerätetree der FRITZ!Box 4050. Die Board-Daten sind aus `FRITZ.Box_7510-08.51.image` entnommen und als ath11k-`board-2.bin` mit der Variante `AVM-FritzBox7510` verpackt.

Der frühe 7510-Ansatz von Leonard Anderweit (OpenWrt-Forum, Dezember 2026) bestätigt denselben SoC und denselben Installationsweg. Sein RAM-Image ist ebenfalls ein Kernel-FIT mit AVM-Header, ohne zusätzlichen Container. Dieser Stand ist auf den aktuellen OpenWrt-Baum, auf beide Hardware-Unterrevisionen und auf die 8-MiB-Grenze der 7510 angepasst.
