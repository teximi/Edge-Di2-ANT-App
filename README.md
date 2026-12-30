# Edge Di2 ANT App

Unofficial Connect IQ data field ("Di2 Gears") showing Shimano Di2 gear and battery on a Garmin Edge Explore 2, via the Di2 private ANT channel.

<p align="center">
  <img src="assets/screenshot.png" alt="Di2 Gears on Garmin Edge Explore 2" width="300" />
</p>

## Disclaimer & Notice

This project is a **personal test prototype** created solely for independent experimentation, research, and personal use. 

- **No Affiliation:** This project is not affiliated with, sponsored by, or endorsed by Shimano Inc. or Garmin Ltd.
- **Trademarks:** Shimano, Di2, Garmin, Connect IQ, and Edge are trademarks of their respective owners.
- **No Warranty:** This software is provided "AS IS" without warranty of any kind, express or implied. Use at your own risk.

---

## Protocol Research & Implementation Details

### 1. Private ANT Channel Parameters
Shimano's wireless transmitter (EW-WU111 / D-Fly) communicates over a proprietary, private ANT channel rather than the open ANT+ Shifting profile. The base channel parameters were reverse-engineered by the open-source community:
- Base ANT parameters and page structure from the archived [kwakeham/DiHack wiki (Internet Archive)](https://web.archive.org/web/20190325000000*/https://github.com/kwakeham/DiHack/wiki).
- D-Fly BLE service references from [NitorCreations/shimano-di2-media-controls](https://github.com/NitorCreations/shimano-di2-media-controls).

| Parameter | Value | Description |
|---|---|---|
| **Network Type** | `Ant.NETWORK_PRIVATE` | Proprietary network key (64-bit) |
| **RF Frequency** | `57` | 2457 MHz |
| **Channel Period** | `8198` | ~4.0 Hz transmission rate |
| **Device Type / Trans Type** | `1` / `5` | `0` for initial wildcard search |
| **Search Timeout** | `10` s low priority | Capped at 30 s by Connect IQ |

### 2. Garmin Edge 128-bit Key Requirement
On Garmin Edge cycling computers (unlike Garmin watches or the Connect IQ simulator), the device firmware's ANT radio driver requires **both** a 64-bit network key and a 128-bit network key to open an `Ant.NETWORK_PRIVATE` channel (Garmin issue CIQQA-454):
- Supplying only a 64-bit key results in a fatal runtime error: `"No 128-bit network key given"`.
- **Working Key Layout:** Setting the 128-bit key as the 8-byte 64-bit key followed by 8 zero bytes (`[key_bytes..., 0, 0, 0, 0, 0, 0, 0, 0]`) enables successful reception on Edge hardware.

### 3. ANT Page Layout
The data field passively listens for broadcast page `0x00` (Shift System Status):
- **Byte 0:** Page number (`0x00`)
- **Byte 1:** Button status / flags
- **Byte 2:** Front gear position (1-based: `1` = small ring, `2` = big ring)
- **Byte 3:** Rear gear position (1-based: `1` = largest cog / easiest, up to 11/12)
- **Byte 4:** Battery state percentage (`0x00` – `0x64` = 0% to 100%)
- **Byte 5:** Shifting mode (`0x00` manual, `0x03` semi-synchro, `0x04` full synchro)
- **Byte 6–7:** Reserved (`0xFF`)

Page `0x11` (acknowledged message) provides total gear counts (`payload[2]` = front count, `payload[3]` = rear count).

---

## Build

### Prerequisites

1. **Garmin Connect IQ Developer Key:**
   Generate a free DER developer key using OpenSSL:
   ```bash
   mkdir -p secrets
   openssl genrsa 4096 | openssl pkcs8 -topk8 -nocrypt -outform DER -out secrets/developer_key.der
   ```

2. **Private ANT Network Key:**
   The 8-byte (64-bit) Shimano Di2 private network key is not included in this repository. You can find the key documented in:
   - The archived [kwakeham/DiHack wiki](https://web.archive.org/web/20190325000000*/https://github.com/kwakeham/DiHack/wiki) under the ANT channel configuration section.
   - Public Di2 ANT reverse-engineering discussion threads.

   Create `secrets/di2_ant.txt` and place the 8 hex bytes in this format:
   ```text
   network_key_64 = XX XX XX XX XX XX XX XX
   ```

### Compile
Run the build script to compile the Connect IQ data field:
```bash
scripts/build.sh    # compiles app to build/Di2Gears.prg
```

---

## Install on Garmin Edge Explore 2

The Edge Explore 2 connects as an MTP device.

### macOS (via libmtp)
Install `libmtp` via Homebrew and compile the upload helper:
```bash
brew install libmtp
P=$(brew --prefix libmtp)
cc scripts/mtp_put.c -o /tmp/mtp_put -I$P/include -L$P/lib -lmtp

# Upload to Garmin/Apps (find the folder ID using `mtp-folders`, default is 14):
/tmp/mtp_put build/Di2Gears.prg 14
```

### Linux

#### Option 1: File Manager / GVFS / jmtpfs
If your desktop environment automatically mounts MTP devices (or using `jmtpfs` / `gvfs-mtp`):
```bash
# Copy directly to the device's Apps folder:
cp build/Di2Gears.prg "/run/user/$UID/gvfs/mtp:host=.../Internal Storage/GARMIN/Apps/"
```

#### Option 2: Using libmtp
Install the `libmtp` development headers and tools:
```bash
# Ubuntu / Debian:
sudo apt install libmtp-dev libmtp-runtime

# Fedora / RHEL:
sudo dnf install libmtp-devel libmtp-examples

# Arch Linux:
sudo pacman -S libmtp
```

Compile and run the upload helper:
```bash
gcc scripts/mtp_put.c -o /tmp/mtp_put -lmtp

# Find the folder ID of Garmin/Apps (usually 14):
mtp-folders

# Upload the file:
/tmp/mtp_put build/Di2Gears.prg 14
```

---

Unplug the Edge afterwards. It will load the new data field on reboot / disconnect.

## License

MIT License — see [LICENSE](LICENSE) for details.
