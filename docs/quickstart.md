# Tinta for ESP32-S3

[Español](../README.md) · [Blood compiler PR](https://github.com/cardotrejos/blood-esp32/pull/1) · [ESP Timer example](../Examples/Uptime/uptime.blood) · [MIT license](../LICENSE)

The ZecTrix NOTE4 keeps three priorities and a focus timer on your desk. The NOTE4C displays a four-ink illustration and a sentence that change at 06:00 local time. The buttons and the clock work with the app closed. Both boards use the same [Blood engine](../Engine) as the Mac and iOS editor.

| NOTE4 · Focus | NOTE4C · Daily print |
| --- | --- |
| ![A 25-minute block with three priorities](media/note4.png) | ![Cordillera in yellow, black, white and red](media/note4c.png) |

These are USB frame readbacks. The owner also checked the physical panels. The editor and daily collection are in Spanish.

## Try the compiler without a board

Use an Apple Silicon Mac with macOS 15 or later, a full Xcode installation, Git, curl, XcodeGen, CMake and [Rustup](https://rustup.rs/) with Cargo on PATH. The tested environment used Xcode 27. The first run downloads pinned dependencies and builds a compiler from source. Allow several minutes.

```sh
git clone https://github.com/cardotrejos/tinta.git
cd tinta
./scripts/native.sh --example
```

Open [uptime.blood](../Examples/Uptime/uptime.blood). The example calls `esp_timer_get_time` when the target is `.BareMetal` and accepts a preview time on the host. The script runs the host tests and emits `build/uptime/libUptime.a` and `build/uptime/Uptime.h`. The archive contains native Xtensa objects. ESP-IDF supplies the peripheral implementation at link time.

To build the full display engine, run `./scripts/native.sh`. The generated header and static library are in `build/device`. See the [compiler guide](https://github.com/cardotrejos/blood-esp32/blob/feat/xtensa-esp32s3/docs/targets.md#esp32-s3-static-libraries) for the bootstrap, ABI and task stack requirements.

## Try the editor

```sh
./script/build_and_run.sh --verify
./scripts/check.sh
```

The preview uses ZeroKit and Metal. Use ⌘1 for **Foco**, ⌘2 for **Almanaque**, ⌘3 for **Nota** and ⌘4 for **Foto**. In the almanac, click the right side of the page to advance. Use ⌘E to export a PNG. In Xcode, use the `TintaIOS` scheme with an arm64 simulator for iPhone or iPad. A physical iOS device requires your own signing team.

## Hardware scope

The [hardware report](pruebas.md) covers one NOTE4 and one NOTE4C with ESP32-S3, 16 MiB flash and 8 MiB PSRAM. Each passed 100 cross-platform comparisons in RAM. A Mac transferred pages over USB and Bluetooth LE, then read back every byte through USB. The NOTE4C advanced from [Cordillera](media/note4c.png) to [Lado A](media/lado-a.png) with a controlled clock transition. Physical iPhone Bluetooth and long-term battery operation remain untested.

Building the examples, editor or firmware never flashes a device. Follow the [installation and recovery guide](instalacion.md#pantallas) before writing to hardware. The guarded installer requires two identical full-flash backups, checks the individual board and validates the spare bank. Keep the backups private. Avoid generic erase or flash commands on these boards.

On an installed board, use `./scripts/check.sh --usb` for the additional hardware comparisons. They leave the displayed page and saved data intact. To pair, hold the up button for two seconds and enter the displayed code in the system dialog.

## Project layout

- [Engine](../Engine) contains the timer, button actions, date selection, pixel overlays and transfer header checks in Blood.
- [Core](../Core) packs 1-, 2- and 4-bit frames on the Apple side.
- [TintaKit](../Kit/Sources/TintaKit) exposes page composition, USB readback and Bluetooth transfer to Swift.
- [Firmware](../Firmware) connects the engine to ESP-IDF, the physical panel drivers, storage and transports.
- [Studio](../Studio) is the native Mac and iOS app.

The independent compiler fork is experimental. The hardware port targets the ESP32-S3 specifically. See [third-party notices](../NOTICE.md) before redistributing binaries.
