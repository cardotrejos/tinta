# Install Tinta

## Mac

The editor runs on Apple Silicon with macOS 15 or later. The mobile app requires iOS or iPadOS 17.4 or later to match [Blood's device and simulator targets](https://github.com/anomalyco/blood/blob/v0.0.24/docs/targets.md). We used Xcode 27 and XcodeGen 2.49.1. For the [compiler example](../Examples/Uptime) alone, the Apple command line tools, Git and curl are sufficient.

For the full app and firmware, select a full Xcode installation. Make sure `git`, `curl`, `xcodegen`, `cmake`, `rustup` and `cargo` are on your PATH. The test suite and [Blood merge preview](blood.md#weekly-review) also use Python 3 and Git 2.38 or newer. [Rustup](https://rustup.rs/) includes Cargo. With Homebrew you can install the other build tools using `brew install xcodegen cmake`.

Run both commands from the repository root.

```sh
./scripts/prepare.sh
./script/build_and_run.sh --verify
```

The first command pins ZeroKit and the ZecTrix dependencies, checks the Blood 0.0.24 archive against its SHA-256 digest, installs Rust 1.99.1 under `vendor/ink-lab/rustup` and builds XCFrameworks for Apple Silicon, iOS devices and arm64 simulators. The Rust bridge supports the optional factory firmware adapter in the CLI. The second command launches the editor. Open the **Display** menu for shortcuts.

## iPhone and iPad

1. Run `./scripts/prepare.sh`, open `Tinta.xcodeproj` and select the `TintaIOS` scheme.
2. Use an arm64 simulator to edit, navigate and export. Bluetooth requires a physical device.
3. To run on a device, select your own team under *Signing & Capabilities*, use an available app identifier and run the project. The repository includes no signing keys or profiles.

## Displays

**Make two matching backups before installing.** The tested boards have an ESP32-S3, 16 MiB of flash and 8 MiB of PSRAM. Other hardware revisions exist. The installer checks the USB identity, flash protection, model and partition layout. Stop if it rejects your board. Do not use `idf.py flash`, `erase-flash` or a dump from another unit. Keep the power connected throughout installation.

### 1. Build with the board disconnected

Install [ESP-IDF 5.5.5](https://github.com/espressif/esp-idf/releases/tag/v5.5.5) for ESP32-S3 and [uv](https://docs.astral.sh/uv/). If you already have ESP-IDF, set `IDF_PATH` to its directory. For a new installation, use a fresh terminal at the Tinta repository root.

```sh
export IDF_PATH="$HOME/esp/esp-idf-v5.5.5"
git clone --recursive --branch v5.5.5 https://github.com/espressif/esp-idf.git "$IDF_PATH"
"$IDF_PATH/install.sh" esp32s3
```

Choose **one model**. Keep the same terminal open for the remaining steps.

```sh
model=note4   # Use note4c for the four-ink display
./scripts/firmware.sh "$model"
```

The initial build downloads Espressif Clang and the [pinned fork revision](../scripts/blood-revision). The Blood 0.0.24 seed checks the exact shape of its OS enum. An [intermediate revision](../scripts/blood-bootstrap-revision) builds the compiler that recognizes `BareMetal` and its updated standard library. The first build can take several minutes. Subsequent builds reuse the cache. The script creates an isolated Python environment for ESP-IDF with esptool 4.14.0.

### 2. Identify the board and choose its backup

Connect one display with a USB data cable, turn it on and list the ports.

```sh
py="$PWD/vendor/ink-lab/idf-venv/bin/python"
"$py" -m serial.tools.list_ports -v
```

Find the `/dev/cu.usbmodem…` entry with USB ID `303A:1001` and use its path below. Both models share this ID. Check the port again after moving the cable, even if macOS reuses the same path.

If the port is missing, check the power switch. E-paper can keep showing an image with the power off. After [light sleep](https://docs.espressif.com/projects/esp-idf/en/v5.5.5/esp32s3/api-guides/usb-serial-jtag-console.html#light-sleep), the Mac may need a fresh USB connection. Before starting a read or write, reconnect the cable with the board awake and list the ports again.

```sh
port=/dev/cu.usbmodemXXXX
```

**Updating Tinta?** Set `backup` to the original backup directory containing the board’s `note4` or `note4c` folder. Skip the next block and continue with [verification](#3-verify-and-install). The installer checks the USB serial number against that board’s manifest.

**First installation only** — Read the full factory flash twice and wait for `2 copies verified`.

```sh
backup="$HOME/Library/Application Support/Tinta/Backup-$(date +%F)"
"$py" scripts/backup.py "$model" "$port" "$backup"
```

Keep the entire backup folder private. The two flash images and `manifest.json` belong to **one physical unit** and can contain personal data. Keep a separate copy outside the checkout. Tinta uses manifests under `Backup-*` in its Application Support directory to identify the connected displays. It still recognizes the original `Respaldo-*` prefix.

### 3. Verify and install

```sh
"$py" scripts/device.py "$model" "$backup" --action audit
"$py" scripts/device.py "$model" "$backup" --port "$port" --action check
```

The offline audit compares the backups and checks the new image without opening a port. The second command resets the board and checks the live flash without writing to it. Close any serial monitors. Proceed only after both checks pass.

```sh
"$py" scripts/device.py "$model" "$backup" --port "$port" --action install
```

On first install, the tool writes Tinta to the spare slot, verifies the bytes and switches the partition table at `0x8000` last. The original bootloader and factory application stay in place. Tinta uses a separate NVS partition for saved pages and timer state. Wait for the panel to finish refreshing. Color takes about 20 seconds.

| Model | Verified factory project | Spare slot starts at | Tinta app size limit | NVS size |
| --- | --- | --- | --- | --- |
| NOTE4 | `xiaozhi` | `0x610000` | `0x360000` | `0x90000` |
| NOTE4C | `note4c_starter` | `0x410000` | `0x360000` | `0x90000` |

### 4. Set the clock and run the comparisons

```sh
(cd Kit && swift run tinta usb "$model" clock)
(cd Kit && swift run tinta usb status)
(cd Kit && swift run tinta usb verify "$model")
```

Every page transfer includes the Apple device’s local time. Sync again after a time zone or daylight saving change. To add another board, repeat the build and backup steps with its own model and port. The Mac can use both at once after installation.

### Return to the factory application

Use the correct model, the current port and the **original** backup path.

```sh
"$py" scripts/device.py "$model" "$backup" --port "$port" --action restore
```

This reselects the original partition table. The Tinta app and its data remain in the spare slot, which the vendor’s next OTA update may reuse. If the tool detects an unfamiliar table, application or bootloader, stop and keep both full reads for recovery. The restore path has been tested with simulated flash. A physical factory restore remains unverified.
