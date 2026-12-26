# Tinta

**Three priorities on your desk. A new print every morning.** Tinta is an e-paper development kit for the ZecTrix NOTE4 and NOTE4C. A [Blood](https://blood-lang.org/) engine runs on the Mac, iOS and the ESP32-S3 inside each display. The timer, buttons and daily collection keep working when you close the app.

[Quick start](docs/quickstart.md) · [Installation and recovery](docs/installation.md) · [Build with TintaKit](docs/kit.md) · [Hardware tests](docs/hardware.md) · [Design](DESIGN.md) · [Blood updates](docs/blood.md) · [Compiler PR](https://github.com/cardotrejos/blood-esp32/pull/1)

| NOTE4 · Focus | NOTE4C · Almanac |
| --- | --- |
| ![My priorities, a 25-minute timer and three tasks](docs/media/note4.png) | ![Ridgeline, a four-ink mountain print with the line “Today, the next bend is far enough.”](docs/media/note4c.png) |
| Press the center button to start or pause. Hold it for one second to check off a task. | The print changes at 6 a.m. local time. Use the side buttons to browse all 32 prints. |

These are the actual 400 × 300 frames read back over USB. See [how Ridgeline gives way to Side A at 6 a.m.](docs/hardware.md#the-6-am-page-turn).

## Try Blood without a board

On an Apple Silicon Mac with the Apple command line tools, Git and curl, run the [ESP Timer example](Examples/Uptime). The first run downloads the pinned toolchains and builds the compiler. Subsequent runs reuse the local cache.

```sh
git clone https://github.com/cardotrejos/tinta.git
cd tinta
./scripts/native.sh --example
```

One [Blood function](Examples/Uptime/uptime.blood) takes a preview time on the Mac and calls `esp_timer_get_time` on the ESP32-S3. The script runs its host tests and emits an Xtensa static library and C header. It never opens a serial port.

The current port is based on [Blood v0.0.24](https://github.com/anomalyco/blood/releases/tag/v0.0.24). Check the [last verified build for each display](docs/hardware.md#blood-v0024-on-hardware). Run `./scripts/blood_review.py` for the [weekly release check](docs/blood.md#weekly-review). The [update guide](docs/blood.md) shows how to test the ESP32-S3 build in QEMU.

## Try the editor

Install the [Mac build tools](docs/installation.md#mac), then run this command from the checkout.

```sh
./script/build_and_run.sh --verify
```

![Tinta on macOS showing the Ridgeline print, the collection and two displays connected over USB](docs/media/mac.png)

Use **Focus** for a timer and three priorities, **Almanac** for daily art, **Note** for a reminder or **Photo** for a picture. Click the right half of a print to turn the page. Try the timer and check off tasks in the preview. **Send** updates the chosen display. **Export PNG** saves an image locally.

<p align="center">
  <img src="docs/media/iphone.png" alt="Focus editor on iPhone" width="233">
  <img src="docs/media/ipad.png" alt="Almanac editor on iPad" width="413">
</p>

You can also render the included scenes from the terminal.

```sh
./scripts/prepare.sh
cd Kit
swift run tinta assets ../build/assets
swift run tinta render ../build/assets/focus.json note4 ../build/priorities
swift run tinta render ../build/assets/print.json note4c ../build/ridgeline
```

## Connect your displays

**Read the [installation and recovery guide](docs/installation.md#displays) before flashing.** The installer requires two identical factory backups and checks the board and spare slot. Building the app or firmware never writes to a display.

- **Mac over USB** — Tinta identifies the board from its local backup, sends a page and reads it back for comparison. Press ⌘R to see the live frame and use the display buttons from your Mac.
- **Mac or iOS over Bluetooth LE** — Hold the up button for two seconds. Find the display from Tinta and enter the six digits in the system pairing dialog. Wait for the display to confirm the page after refreshing.
- **Offline** — The NOTE4 supports blocks of 1–90 minutes. The NOTE4C includes 32 original captions and variations on eight illustrations. Pin an image or let the next print arrive in the morning.

Tinta is an independent, experimental project. We tested two physical boards over USB and Bluetooth LE from a Mac. The iPhone and iPad tests used simulators. Bluetooth from a physical iPhone remains unverified. Read the [test report](docs/hardware.md) for the hardware revisions, results and remaining limits.

## Build with the kit

| Component | What it does |
| --- | --- |
| [Engine](Engine) | Blood manages focus state, button actions, the daily print, pixel overlays and packet validation on both Apple and Xtensa. |
| [Core](Core) | Blood packs 1-, 2- and 4-bit images on Apple devices. |
| [TintaKit](Kit/Sources/TintaKit) | Swift composes scenes and handles USB and Bluetooth transfers. Start with [a small Swift example](docs/kit.md). |
| [Studio](Studio) | SwiftUI provides native controls. [ZeroKit](https://github.com/OskarGroth/ZeroKit) and Metal display the packed page and track taps on it. |
| [Firmware](Firmware) | ESP-IDF handles startup, peripherals, storage, communications and panel drivers. The [Blood fork](https://github.com/cardotrejos/blood-esp32) generates native ELF32 Xtensa objects for the firmware link. |

```sh
./scripts/check.sh          # Blood, Swift, release checks and the C protocol adapter
./scripts/check.sh --usb    # 100 extra comparisons per connected board, in RAM
./scripts/native.sh         # Build the display engine for ESP32-S3
```

## License

Original code, illustrations and captions are available under the [MIT license](LICENSE). See [third-party notices](NOTICE.md) for the dependencies. Developed with assistance from Codex.
