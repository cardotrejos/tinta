# Attribution and third-party notices

Tinta’s original source, captions and illustrations are available under the [MIT license](LICENSE). Third-party components retain their own licenses. The product names identify the boards tested in this independent project.

## App and engine

- [Blood 0.0.22](https://github.com/anomalyco/blood/tree/v0.0.22), © 2026 Anomaly. [MIT license](Studio/Resources/Notices/Blood.txt), [third-party notices](Studio/Resources/Notices/Blood-Third-Party.txt) and [Unicode license](Studio/Resources/Notices/Unicode.txt). The ESP32-S3 build uses a [development fork](https://github.com/cardotrejos/blood-esp32) pinned in [scripts/blood-revision](scripts/blood-revision).
- [ZeroKit](https://github.com/OskarGroth/ZeroKit/tree/0214052b68086297b876bdde1e4df96e17275bcb), © 2026 Oskar Groth / Cindori. [MIT license](Studio/Resources/Notices/ZeroKit.txt). The Metal preview draws on the [author’s technical guide](https://oskargroth.com/blog/zerokit-metal-ui).
- The optional factory protocol adapter links [zectrix-local-push-sdk](https://github.com/itopinion/zectrix-local-push-sdk/tree/0dc44c31ba70ec0c2a558ec53de902663e45d3d3), © 2025 Shenzhen Xinzhi Future Technology Co., Ltd. and contributors. [MIT license](Bridge/Notices/Zectrix.txt) and [Opus notice](Bridge/Notices/Opus-COPYING.txt). [Cargo.lock](Bridge/Cargo.lock) records the dependency versions.

## Firmware

- Monochrome panel support uses [zectrix-note4-epd-demo](https://github.com/itopinion/zectrix-note4-epd-demo/tree/ca285c98ed0641f86780edb1f5ec77b0335fe649), © 2026 Zectrix Lab. [MIT license](Firmware/Notices/zectrix-epd.txt).
- The four-ink panel driver adapts the [initialization sequence from youn-ink-fourcolor-firmware](https://github.com/LazyYoun/youn-ink-fourcolor-firmware/blob/2bp/firmware/main/boards/zectrix-s3-epaper-4.2/custom_lcd_display.cc), © 2026 macheng2017. [MIT license](Firmware/Notices/youn-ink.txt).
- [ESP-IDF 5.5.5](https://github.com/espressif/esp-idf/tree/v5.5.5) and [Espressif LLVM](https://github.com/espressif/llvm-project/releases/tag/esp-22.1.4_20260825) are installed separately. Retain the applicable notices for linked libraries when redistributing binaries.

## Published images

The app icon is drawn with [Core Graphics](scripts/icon.swift). Pages come from the [scene renderer](Kit/Sources/TintaKit) and [Blood engine](Engine). The app screenshots show the included samples. The two panel images are digital frame readbacks. Factory backups and pairing information remain private.
