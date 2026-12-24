# Tinta quick start

[Project overview](../README.md) · [Compiler PR](https://github.com/cardotrejos/blood-esp32/pull/1) · [ESP Timer example](../Examples/Uptime/uptime.blood) · [MIT license](../LICENSE)

Pick a starting point. You can try the compiler or use the editor without a display.

## Compile a Blood function for Xtensa

Start on an Apple Silicon Mac with macOS 15 or later, Apple’s command line tools, Git and curl. The first run downloads the Blood seed, source and Espressif LLVM, then builds the two compiler stages. This can take several minutes. The compiler path works independently of the app and ESP-IDF.

```sh
git clone https://github.com/cardotrejos/tinta.git
cd tinta
./scripts/native.sh --example
```

Open [uptime.blood](../Examples/Uptime/uptime.blood). The example calls `esp_timer_get_time` when the target is `.BareMetal` and accepts a preview time on the host. The script runs two host tests and emits `build/uptime/libUptime.a` and `build/uptime/Uptime.h`. The archive contains native Xtensa objects. ESP-IDF supplies the timer implementation at link time.

To build the full display engine, run `./scripts/native.sh`. The generated header and static library are in `build/device`. See the [compiler guide](https://github.com/cardotrejos/blood-esp32/blob/feat/xtensa-esp32s3/docs/targets.md#esp32-s3-static-libraries) for the bootstrap, ABI and task stack requirements.

## Edit a page

Install the [Mac prerequisites](installation.md#mac) and run these commands in the same checkout.

```sh
./script/build_and_run.sh --verify
./scripts/check.sh
```

| Shortcut | Action |
| --- | --- |
| ⌘1 | Focus. Edit three priorities and try the timer. |
| ⌘2 | Almanac. Click either half of a print to browse. |
| ⌘3 | Note. Fit a heading and message to the page. |
| ⌘4 | Photo. Choose a file, crop it and try dithering. |
| ⌘E | Export a PNG of the visible page. |
| ⌘R | Read the current display over USB. |
| ⌘Return | Send the draft to the selected display or open Bluetooth. |

For iPhone and iPad, open `Tinta.xcodeproj` in Xcode and run the `TintaIOS` scheme on an arm64 simulator. A physical device requires your own signing team.

## Use a real panel

The [hardware report](hardware.md) covers one NOTE4 and one NOTE4C with ESP32-S3, 16 MiB flash and 8 MiB PSRAM. The [installation and recovery guide](installation.md#displays) explains how to make two matching backups, check the spare slot and install Tinta. Keep the backups private. Avoid generic erase and flash commands.

On an installed board, use `./scripts/check.sh --usb` for additional comparisons in RAM. The test leaves the displayed page and saved data intact. To pair, hold the up button for two seconds and enter the displayed code only in the system dialog.

For a custom client, start with the [Swift examples and wire format](kit.md). For a new board, check the panel controller, pinout, power sequencing and flash layout before adapting the [firmware](../Firmware). The compiler target covers ESP32-S3 only.
