# Hardware validation

## Blood v0.0.24 on hardware

On December 26, 2026 we built [Tinta at `701db0b`](https://github.com/cardotrejos/tinta/commit/701db0b4f383b4746845a824c7ad62102a84f790) with [the ESP32-S3 port at `1a706857`](https://github.com/cardotrejos/blood-esp32/commit/1a7068578750c743be972df563cf20e0a4785d06). Both images are 6,880 bytes smaller than the v0.0.23 builds. The application version stays at Tinta 0.2.1.

| Display | v0.0.24 image | Last build verified on the board | USB comparisons with the Mac |
| --- | ---: | --- | ---: |
| NOTE4 | 586,720 bytes | v0.0.24 | 100/100 |
| NOTE4C | 1,537,472 bytes | [v0.0.23](#december-26-2026-hardware-update) | 100/100 on v0.0.23 |

**NOTE4.** We read the Tinta slot twice and saved a copy after the reads matched. The original bootloader and factory app matched their backups. After installation, we read back the entire application and compared it byte for byte with the v0.0.24 build. The board restarted with the same timer, selected priority, completed tasks and session count. All 15,000 bytes of the monochrome frame matched the previous frame.

The NOTE4 reported a 1.302-second refresh, a valid clock and no panel or storage errors. Each IPC task retained 1,812 bytes of stack. The USB checks cover timer logic, page selection and drawing. We did not repeat Bluetooth pairing or inspect the physical ink during this update.

**NOTE4C.** The Mac did not detect a USB serial port for this board during the v0.0.24 run. We left its firmware untouched. The [emulator checks](blood.md#december-26-2026-verification) cover four-ink drawing with the new compiler. Physical validation of this build is pending.

## December 26, 2026 hardware update

The [ESP32-S3 compiler at `15bddef4`](https://github.com/cardotrejos/blood-esp32/commit/15bddef48d2e9f5f7596e13acb2956d9a7990e70) incorporates [Blood v0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23). Tinta’s application version remains `0.2.1`. We distinguished the builds by reading back the complete application and comparing it with the local binary. The original bootloader and factory application matched their backups.

The NOTE4C booted the new image and passed 100 USB comparisons against the Mac. Its 30,000-byte four-ink frame matched both the pre-update frame and the same print in Tinta’s gallery. The board reported a 20.25-second refresh, a valid clock and no panel or storage errors. Both IPC tasks retained at least 1,812 bytes of stack during this run.

The NOTE4 also booted the new image and passed 100 USB comparisons against the Mac. Its 15,000-byte monochrome frame was unchanged. The timer duration, selected priority, completed tasks and session count survived the update. The clock was valid, both IPC tasks retained at least 1,812 bytes of stack and the device reported no panel or storage errors.

| Application image | December 24 | December 26 | Change |
| --- | ---: | ---: | ---: |
| NOTE4 | 594,240 bytes | 593,600 bytes | −640 bytes |
| NOTE4C | 1,544,960 bytes | 1,544,352 bytes | −608 bytes |

These checks compare digital frames. We did not repeat the Bluetooth pairing or assess the physical ink during this update.

## December 24, 2026 release

**December 24, 2026 · [Tinta 0.2.1](https://github.com/cardotrejos/tinta/tree/b18a8c6f2d52bf7ef60c9362502ca3d616d639e6) · ESP32-S3 · ESP-IDF 5.5.5.** One NOTE4 and one NOTE4C were connected to an Apple Silicon Mac. Both have 16 MiB of flash and 8 MiB of PSRAM. Each runs the [Blood engine](../Engine) compiled to native Xtensa code. The [compiler PR](https://github.com/cardotrejos/blood-esp32/pull/1) describes the target and ABI.

These results apply to the firmware installed on December 24. See [Blood updates](blood.md) for tests of the newer compiler in the ESP32-S3 emulator.

| Test | NOTE4 | NOTE4C |
| --- | --- | --- |
| Boot and status | `engine=blood` · Focus, 25 min | `engine=blood` · Almanac, Ridgeline |
| In-memory comparison against the Mac | 100/100 | 100/100 |
| USB transfer and readback | 15,000 matching bytes | 30,000 matching bytes |
| Visible frame CRC32 | `50687d5a` | `e025dfd7` |
| State after the update | Paused with 24:55 left | Daily mode, local clock active |

| NOTE4 readback | NOTE4C readback |
| --- | --- |
| ![My priorities with the first task selected](media/note4.png) | ![Ridgeline on the four-ink display](media/note4c.png) |

The installer read back each new firmware image and verified the original bootloader and factory app. After restarting, the Mac sent the English pages to both displays, read the visible frames and compared every byte. Both boards retained their original timer or daily settings. The images above come from the device framebuffers. A digital readback cannot measure physical contrast, glare or persistent ink.

## The 6 a.m. page turn

We moved the NOTE4C clock to 05:59:51 on the following morning. No page or key command was sent during the transition. The refresh counter advanced once. The color refresh took 20.244 seconds. At 06:00:22 all 30,000 bytes matched the second print in the collection.

| Before 06:00 · Ridgeline | After 06:00 · Side A |
| --- | --- |
| ![Mountains and a rising sun](media/note4c.png) | ![A turntable with the caption “Let one song play all the way through.”](media/side-a.png) |
| CRC32 `e025dfd7` | CRC32 `efb8a5f3` |

We then restored local time and verified the clock, first print and original 30,000 bytes. This test used USB power and the board’s daily mode.

## Repeat the comparisons without changing the page

Complete the [installation](installation.md) and leave the original local backups in place. Connect the boards and close other serial monitors.

```sh
./scripts/check.sh --usb
cd Kit
swift run tinta usb note4 read ../build/note4-readback.png
swift run tinta usb note4c read ../build/note4c-readback.png
```

`TINTA TEST` runs 100 cases per board in a temporary 400 × 300 monochrome buffer. The Mac calculates the focus state, daily edition and CRC32 of the 15,000 rendered bytes with the same [Blood program](../Engine/packet.blood). It compares all three values to the USB response. These cases run entirely in RAM. The four-ink transfer and panel inspections are separate tests.

The checksums in the table apply to these exact pages and states. A timer tick, a different task or a new print can change the result. The English focus template has base CRC32 `3a840532`. Drawing the timer and selection gives the visible CRC32 `50687d5a`. [USBBoard.send](../Kit/Sources/TintaKit/USB.swift) checks both layers.

## Bluetooth LE

This test **replaces the current page**. Export an image first if you want to keep it. A PNG preserves the pixels only.

1. In the editor, choose Focus for NOTE4 or Almanac for NOTE4C. On the Mac, use **Send via Bluetooth** to select the radio while a USB cable is attached.
2. Hold the up button on the display for two seconds. Wait for the code. The color panel takes about 20 seconds.
3. Find the display, choose the model and enter the code only in the system pairing dialog. Wait for the display to confirm the page after it refreshes.
4. Inspect the physical panel, then read it over USB and compare the result to the editor. Press the center button on NOTE4C to return to the daily collection.

With Tinta 0.2.0 on both boards, the Mac completed discovery, pairing, transfer, refresh and acknowledgment. An independent USB read matched all 15,000 bytes on NOTE4 and all 30,000 bytes on NOTE4C. The owner confirmed the orientation and legibility of both physical panels. The English 0.2.1 update uses the same Bluetooth implementation. The checks above for the English frames used USB.

## Development checks

- **Engine and SDK** — `./scripts/check.sh` checks both Blood packages, runs 12 Blood tests, eight Swift tests and the offline release and emulator checks, and exercises the C protocol adapter with AddressSanitizer and UndefinedBehaviorSanitizer.
- **Installer** — Six [simulated flash tests](../scripts/test_device.py) check write order, repeat installs, factory table selection, divergent copies, board identity, overlapping partitions and failed readbacks. After building firmware, run `vendor/ink-lab/idf-venv/bin/python scripts/test_device.py -v`. The tests use no ports.
- **December 24 compiler** — The first English build of Tinta 0.2.1 used [75f5766e](https://github.com/cardotrejos/blood-esp32/commit/75f5766efc13b8b7d2ca47d2f467fc79c5d0e284) and Espressif Clang 22.1.4. That compiler distinguished `.BareMetal` from `.Wasm`. Its generated header and 15 ELF32 objects matched the engine built by [2e7a8895](https://github.com/cardotrejos/blood-esp32/commit/2e7a8895) for 0.2.0, in order, byte for byte. Four archive member names changed. The comparison covers the Blood engine. The firmware images contain different page data.
- **Peripheral example** — [Uptime](../Examples/Uptime) passed two host tests. A relocatable Xtensa link resolved `esp_timer_get_time` with ESP-IDF’s `libesp_timer.a`. A separate WebAssembly module returned the four expected preview values with zero imports. This example was tested separately from the firmware.
- **Mac** — Nine window captures in each appearance were compared with the expected page after changing editors, prints and durations. The checks exercise Metal updates and the editor’s error recovery. The transport checks used the app’s actual components in a test host.
- **iPhone and iPad** — Four XCUITests per simulator exercised navigation, page taps, 15/25/45-minute selection, accessibility text sizing and the light and dark transfer views. We also built the Release target for iOS devices without signing.
- **Limits** — Physical iPhone Bluetooth, long-term battery operation, panel wear, other board revisions, the factory Wi-Fi adapter and a physical return to the factory app remain unverified.

## What the boards caught

An Xtensa prologue could overwrite the sixth argument in register A7. The target now omits the frame pointer and retains bounds checks. Adding thread-local data also required larger ESP-IDF IPC task stacks. At 3,072 bytes per IPC task the smallest observed margin after pairing exceeded 1,600 bytes. Review the [target guide](https://github.com/cardotrejos/blood-esp32/blob/feat/xtensa-esp32s3/docs/esp32s3.md) before changing the workload or linking other components.
