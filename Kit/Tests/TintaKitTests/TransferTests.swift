import Foundation
import XCTest
@testable import TintaKit

final class TransferTests: XCTestCase {
    func testPrintCaptionsFitWithoutAnIsolatedLastWord() throws {
        let sheet = try Sheet()
        let font = "Georgia-Bold"
        let sample = "Today, the next bend is far enough."
        let words = sample.split(separator: " ")
        let pair = try XCTUnwrap(sheet.balancedPair(words, width: 368, size: 26, font: font))
        XCTAssertEqual(pair, ["Today, the next bend", "is far enough."])
        XCTAssertNil(sheet.balancedPair(words, width: 10, size: 26, font: font))
        for entry in Almanac.entries {
            let words = entry.line.split(separator: " ")
            if let lines = sheet.balancedPair(words, width: 368, size: 26, font: font) {
                XCTAssertEqual(lines.joined(separator: " "), entry.line)
                XCTAssertTrue(lines.allSatisfy { sheet.measure($0, 26, font) <= 368 })
                XCTAssertGreaterThan(lines[1].split(separator: " ").count, 1, entry.name)
            }
        }
    }

    private func status(_ model: UInt8, _ state: UInt8, _ crc: UInt32 = 0) -> Data {
        var reply = Data([1,model,state,0])
        withUnsafeBytes(of: crc.littleEndian) { reply.append(contentsOf: $0) }
        return reply
    }

    func testAllModesAndBLEPacketBoundaries() throws {
        for profile in Profile.allCases {
            let scene = profile == .mono ? Scene.focus : Scene.artwork(4)
            let update = try Update(scene: scene, profile: profile, pin: true, now: 1_798_119_213)
            let model: UInt8 = profile == .color ? 2 : 1
            XCTAssertEqual(update.header.count, 16)
            XCTAssertEqual(update.header[4], profile.panel.bits)
            XCTAssertEqual(update.header[5], profile == .mono ? 25 : 0)
            XCTAssertEqual(update.header[6], profile == .color ? 1 : 0)
            XCTAssertThrowsError(try RadioTransfer(update, mtuPayload: 15))
            for bytes in [16,20,182,240,512] {
                var link = try RadioTransfer(update, mtuPayload: bytes)
                XCTAssertThrowsError(try link.didWrite())
                XCTAssertEqual(try link.read(status(model, 0)), .write(update.header))
                XCTAssertEqual(link.fraction, 0)
                var sent = Data()
                var step = try link.didWrite()
                while case let .write(chunk) = step {
                    XCTAssertGreaterThan(chunk.count, 0)
                    XCTAssertLessThanOrEqual(chunk.count, min(bytes,240))
                    XCTAssertEqual(link.acknowledged, sent.count)
                    sent.append(chunk)
                    step = try link.didWrite()
                }
                XCTAssertEqual(sent, update.payload)
                XCTAssertEqual(link.fraction, 1)
                XCTAssertEqual(step, .readAfterPaint)
                XCTAssertEqual(try link.read(status(model, 2)), .readAfterPaint)
                XCTAssertThrowsError(try link.read(status(model, 4)))
                XCTAssertThrowsError(try link.read(status(model, 3, update.checksum ^ 1)))
                XCTAssertEqual(try link.read(status(model, 3, update.checksum)), .complete)
                XCTAssertThrowsError(try link.read(status(model, 3, update.checksum)))
                XCTAssertThrowsError(try link.didWrite())
            }
        }
    }

    func testWrongPeerOrProtocolCannotBeginTransfer() throws {
        let update = try Update(scene: .focus, profile: .mono)
        var link = try RadioTransfer(update, mtuPayload: 182)
        for malformed in [Data(), Data([1,1,0]), status(2,0), status(1,1), status(1,2),
                          status(1,3,update.checksum), status(1,4), Data([2,1,0,0,0,0,0,0]),
                          Data([1,1,0,2,0,0,0,0])] {
            XCTAssertThrowsError(try link.read(malformed))
        }
        XCTAssertEqual(link.acknowledged, 0)
        XCTAssertEqual(RadioTransfer.service(for: .mono), RadioTransfer.service(for: .gray))
        XCTAssertNotEqual(RadioTransfer.service(for: .mono), RadioTransfer.service(for: .color))
        XCTAssertThrowsError(try Update(scene: .focus, profile: .gray))
        XCTAssertThrowsError(try Update(scene: .focus, profile: .color))
        XCTAssertThrowsError(try Update(scene: .note, profile: .mono, now: 0))
        XCTAssertThrowsError(try Update(scene: .note, profile: .color, now: 4_102_444_800))
    }

    func testFocusAndDisplayState() throws {
        var f = Focus(minutes: 1)
        f.press(.play)
        XCTAssertFalse(f.tick(seconds: 59))
        XCTAssertEqual(f.remaining, 1)
        XCTAssertTrue(f.tick(seconds: 1))
        XCTAssertEqual(f.sessions, 1)
        XCTAssertEqual(f.remaining, 0)
        XCTAssertFalse(f.isRunning)
        f.press(.play)
        XCTAssertEqual(f.remaining, 60)
        f.press(.check)
        XCTAssertEqual(f.selected, 1)
        XCTAssertEqual(f.checked, 1)
        let data = try BoardStatus("TINTA 1 NOTE4 mode=focus bits=1 selected=1 done=1 minutes=1 remaining=60 sessions=1 running=1 panel=0 store=0")
        XCTAssertEqual(data.focus, f)
        XCTAssertTrue(data.healthy)
        XCTAssertThrowsError(try BoardStatus("TINTA 1 NOTE4C bits=1 mode=focus"))
        XCTAssertThrowsError(try BoardStatus("TINTA 1 NOTE4 bits=1 mode=focus bits=1"))
        XCTAssertThrowsError(try Focus(minutes: 1, selected: 3, checked: 0, remaining: 5, sessions: 0, running: true))
        let base = try Scene.focus.base(for: .mono)
        XCTAssertNotEqual(try f.overlay(base), try Scene.focus.render(for: .mono))
    }

    func testDailyCollectionChangesAtSixLocal() throws {
        let six = 20_811 * 86_400.0 + 21_600
        for offset in [-18_000, 0, 32_400] {
            let zone = try XCTUnwrap(TimeZone(secondsFromGMT: offset))
            let t = Date(timeIntervalSince1970: six - Double(offset))
            XCTAssertEqual(Almanac.index(at: t.addingTimeInterval(-1), zone: zone), 31)
            XCTAssertEqual(Almanac.index(at: t, zone: zone), 0)
            XCTAssertEqual(Almanac.index(at: t.addingTimeInterval(32 * 86400), zone: zone), 0)
        }
        var images = Set<UInt32>()
        for i in 0..<32 {
            let frame = try Scene.artwork(i).render(for: .color)
            XCTAssertEqual(frame.bytes.count, 30_000)
            images.insert(Update.crc(Data(frame.bytes)))
        }
        XCTAssertEqual(images.count, 32)
    }
}
