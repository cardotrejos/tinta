# Build a page with TintaKit

After [preparing the checkout](installation.md#mac), add [Kit](../Kit) as a local Swift package in Xcode and select the `TintaKit` product. The package uses the XCFrameworks built by `scripts/prepare.sh`. It targets Apple Silicon Macs on macOS 15 or later and arm64 devices on iOS or iPadOS 17.4 or later.

## Render a preview

```swift
import Foundation
import TintaKit

func priorities(at destination: URL) throws -> Update {
    let page = Scene(.focus, title: "This morning", tasks: [
        "Sketch the first idea",
        "Take a break",
        "Review the paper proof"
    ], minutes: 25)
    let preview = try page.render(for: .mono)
    try preview.png().write(to: destination, options: .atomic)
    return try Update(scene: page, profile: .mono)
}
```

`render` draws the timer and current task state for a preview without hardware. `Update` prepares the base layer so the board can draw those elements in response to its buttons.

For a print, use `Scene.artwork(0)` and the `.color` profile. Change `body` to supply your own caption. Pass `pin: true` to `Update` to keep the page until you return to the collection. For a photo, use `Scene(.photo, photo: data, fill: true, dither: true)`. The editor uses [the same scenes](../Kit/Sources/TintaKit/Scene.swift).

## Send a page

This macOS example **replaces the page on the chosen display**. USB discovery only includes boards with a matching [local backup manifest](installation.md#displays).

```swift
#if os(macOS)
func send(_ page: Update, to display: USBBoard) async throws -> Frame {
    let receipt = try await display.send(page)
    print(receipt.model, receipt.bytes, receipt.crc)
    return try await display.snapshot()
}

let displays = USBBoard.connected()
#endif
```

Present `displays` and let the user choose before calling `send`. The kit checks the model, receives the base CRC32 and reads back the complete frame. In Focus, it draws the state returned by the board on the base layer before comparing. A button press or timer tick can change that second image. Use `status()` to inspect the device without sending a new page.

On macOS and iOS, keep a [NearbyPrinter](../Kit/Sources/TintaKit/NearbyPrinter.swift) on the main actor. Add `NSBluetoothAlwaysUsageDescription` to the app. Start `search(page)` from a user action, present `choices` and call `choose(_:)` with the selected display. The operating system requests the code during pairing. Observe `phase`, `fraction` and `receipt`. A progress value of 100% means the bytes arrived. Wait for `.finished` before telling the user the screen has refreshed. Calling `cancel()` ends the local session. A refresh already in progress can finish on the board.

## Pixels and new displays

[Core](../Core/pixels.blood) scans each row from left to right, starting at the top left. The first pixel occupies the high bits of the first byte. Rows start on byte boundaries and take `(width × bits + 7) / 8` bytes using integer division.

| Profile | Bits | Ink codes in order | Bytes at 400 × 300 |
| --- | ---: | --- | ---: |
| `.mono` | 1 | Black, white | 15,000 |
| `.color` | 2 | Black, white, yellow, red | 30,000 |
| `.gray` | 4 | Black through white in 16 steps | 60,000 |

For a different frame size, define its geometry and palette.

```swift
func thumbnail(_ rgba: [UInt8]) throws -> Frame {
    let panel = try Panel(width: 296, height: 128, bits: 2,
                          palette: [0,0,0, 255,255,255, 255,255,0, 255,0,0])
    return try Frame(panel: panel, rgba: rgba, dither: true)
}
```

Supply four RGBA bytes per pixel and an RGB triple for each ink code. `Frame.damage(from:)` finds the changed rectangle. The current wire protocol assumes 400 × 300. To support a third board, add its profile, adapt the dimensions and validation in [Engine](../Engine), and implement a [panel driver](../Firmware/main) with the correct pins, power sequence and waveforms. The documented flash offsets apply only to the two tested models.

## Tinta v1 wire format

A [16-byte header](../Kit/Sources/TintaKit/Transfer.swift) precedes the uncompressed image. The same [Blood validator](../Engine/packet.blood) runs on Apple devices and both boards.

| Bytes | Meaning |
| --- | --- |
| 0–2 | `54 49 01` in hexadecimal |
| 3 | 0 for an image, 1 for interactive focus |
| 4 | 1 or 4 for NOTE4, 2 for NOTE4C |
| 5 | 1–90 minutes for 1-bit focus, 0 for an image |
| 6 | 1 pins a NOTE4C image, 0 permits the next edition. Always 0 on NOTE4. |
| 7 | Reserved, must be 0 |
| 8–11 | Unix timestamp plus the local offset at that instant, little-endian UInt32, from 2024 up to but excluding 2100 |
| 12–15 | CRC32 of the base page bytes, little-endian UInt32 |

The clock keeps local wall time. Sync again after travel or daylight saving changes. The checksum detects transfer errors. Bluetooth pairing establishes the peer identity.

### USB

Each [serial command](../Firmware/main/wire.c) at 115200 baud ends in LF.

1. Send `TINTA?` and check the model.
2. Write `TINTA SEND`, LF and the 16 header bytes.
3. Wait for `READY` before writing the full binary page.
4. Check for `SHOWN`, a space and the base CRC32 as eight hexadecimal digits.
5. Send `TINTA READ` to receive `FRAME bits size crc`, LF and exactly that many bytes from the visible frame. Check their CRC32.

`TINTA TEST seed` runs an in-memory comparison without refreshing the panel. `TINTA CLOCK seconds` sets the clock. `TINTA KEY action` simulates one of the [supported buttons](../Kit/Sources/TintaKit/Device.swift). If Bluetooth is active, close the session with the center button before sending over USB.

### Bluetooth LE

The NOTE4 and NOTE4C service identifiers end in `31` and `32` respectively. The shared characteristic ends in `33`. See [RadioTransfer](../Kit/Sources/TintaKit/RadioTransfer.swift) for the full identifiers.

1. Start Bluetooth on the display and connect to its model-specific service. Read eight status bytes. The first four are version 1, model 1 or 2, phase and a reserved zero. The final four contain the little-endian CRC32 on completion.
2. In phase 0, write the header in a single operation. Wait for acknowledgment of each write before sending the next chunk, up to 240 bytes or the negotiated limit, whichever is smaller.
3. After the final chunk, phase 2 indicates that the panel is refreshing. Phase 3 confirms the page with its CRC32. Phase 4 indicates failure. The [hardware tests](hardware.md) also compare an independent USB readback.

The optional [TintaZectrix adapter](../Kit/Sources/TintaZectrix) uses the factory SDK. Tinta firmware communicates over USB and Bluetooth LE.
