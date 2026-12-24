import XCTest
import TintaKit
import TintaZectrix

final class PixelsTests: XCTestCase {
    func testAllPalettesRoundTrip() throws {
        for profile in Profile.allCases {
            let palette = profile.panel.palette
            let pixels = (0..<(400*300)).flatMap { i -> [UInt8] in
                let idx = i * 3 % palette.count
                return [palette[idx], palette[idx+1], palette[idx+2], 255]
            }
            let frame = try Frame(panel: profile.panel, rgba: pixels, dither: true)
            XCTAssertEqual(frame.bytes.count, Int(profile.panel.bits) * 15000)
            XCTAssertEqual(try frame.rgba(), pixels)
            XCTAssertEqual(try frame.png().prefix(4), Data([137, 80, 78, 71]))
        }
    }

    func testGenericPanelAndDamage() throws {
        let panel = try Panel(width: 11, height: 6, bits: 1, palette: [0,0,0, 255,255,255])
        let a = try Frame(panel: panel, packed: [UInt8](repeating: 0, count: 12))
        var edited = a.bytes
        edited[3] = 128
        edited[7] = 32
        let b = try Frame(panel: panel, packed: edited)
        XCTAssertEqual(try b.damage(from: a), CGRect(x: 8, y: 1, width: 3, height: 3))
        XCTAssertNil(try a.damage(from: a))
        XCTAssertThrowsError(try Frame(panel: panel, rgba: []))
        XCTAssertThrowsError(try Panel(width: Int.max, height: 1, bits: 1, palette: panel.palette))
    }

    func testRejectExternalAddress() async {
        for ip in ["8.8.8.8","254.0.0.1","localhost","127.0.0.1/path","10.0.0.1@other","192.168.44.900"] {
            do { _ = try await Stock.sendNote4(png: Data(), gray: false, ip: ip); XCTFail("Unexpected send") }
            catch { XCTAssertTrue(error.localizedDescription.contains("IPv4")) }
        }
    }
}
