#if os(macOS)
import XCTest
import AppKit
import ScreenCaptureKit
import ZeroKitMac
import TintaKit
@testable import TintaStudio

/// Runs inside the Mac app. Only this process's Tinta window is eligible
/// for capture. This suite never posts events to another application.
@MainActor
final class WorkspaceTests: XCTestCase {
    private func wait(_ operation: String, seconds: Int = 10,
                      until ready: () -> Bool) async throws {
        for _ in 0..<(seconds * 20) {
            if ready() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw InkError.invalid("Tiempo agotado en \(operation).")
    }

    // Average original image and actual Metal area in the same color space.
    // Resampling, display profiles and subpixel edges can change individual bytes.
    private func samples(_ image: CGImage) throws -> [UInt8] {
        let width = 80, height = 60
        let rgb = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x:0, y:0, width:width, height:height))
        let data = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: data, count: width * height * 4))
    }

    private func snapshot(_ title: String) async throws {
        let app = TintaApp.workspace
        try await wait("render") { !app.isRendering && !app.busy && (app.live != nil || app.canSend) }
        try await Task.sleep(for: .milliseconds(480))
        let window = try XCTUnwrap(NSApp.windows.first { $0.isVisible && $0.contentView != nil && $0.frame.width >= 950 })
        func canvas(_ v: NSView) -> ZeroKitCanvasView? {
            if let v = v as? ZeroKitCanvasView { return v }
            for s in v.subviews { if let result = canvas(s) { return result } }
            return nil
        }
        let metal = try XCTUnwrap(canvas(try XCTUnwrap(window.contentView)))
        XCTAssertNotNil(metal.lastScene)
        XCTAssertEqual(metal.bounds.width / metal.bounds.height, 4.0/3, accuracy: 0.012)
        let owned = try await SCShareableContent.currentProcess
        let source = try XCTUnwrap(owned.windows.first { $0.windowID == CGWindowID(window.windowNumber) })
        let filter = SCContentFilter(desktopIndependentWindow: source)
        let settings = SCStreamConfiguration()
        settings.width = Int(source.frame.width * window.backingScaleFactor)
        settings.height = Int(source.frame.height * window.backingScaleFactor)
        settings.showsCursor = false
        settings.ignoreShadowsSingleWindow = true
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: settings)
        let r = metal.convert(metal.bounds, to: nil)
        let zoom = CGFloat(image.width) / window.frame.width
        let area = CGRect(x: r.minX * zoom, y: (window.frame.height - r.maxY) * zoom,
                          width: r.width * zoom, height: r.height * zoom)
        let visible = try samples(XCTUnwrap(image.cropping(to: area)))
        let expected = try samples(XCTUnwrap(app.visibleFrame).image())
        let delta = zip(visible, expected).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        let average = Double(delta) / Double(expected.count / 4 * 3 * 255)
        print("Visual difference \(title) \(average)")
        XCTAssertLessThan(average, 0.045, "The displayed page must match the current editor.")
        let attachment = XCTAttachment(data: try Raster.png(image), uniformTypeIdentifier: "public.png")
        attachment.name = title
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testDesktop() async throws {
        let app = TintaApp.workspace
        try await wait("ventana") { NSApp.windows.contains { $0.isVisible && $0.frame.width >= 950 } }
        app.select(.almanac)
        app.choosePrint(0)
        try await snapshot("Almanaque")
        app.printPage.body = "Esta frase se conserva."
        app.choosePrint(1)
        app.choosePrint(0)
        XCTAssertEqual(app.printPage.body, "Esta frase se conserva.")
        app.restorePhrase()
        app.choosePrint(1)
        try await snapshot("Lamina")
        app.select(.focus)
        try await snapshot("Foco")
        for value in [15, 45, 26] {
            app.focus.minutes = value
            try await snapshot("Minutos-\(value)")
            XCTAssertEqual(app.timer.minutes, value)
        }
        app.focus.minutes = 25
        try await wait("duración inicial") { app.canSend }
        app.check(0)
        XCTAssertEqual(app.timer.selected, 1)
        XCTAssertEqual(app.timer.checked, 1)
        app.preview(.play)
        XCTAssertTrue(app.timer.isRunning)
        try await snapshot("Prueba")
        app.preview(.play)
        app.focus.tasks[0] = "Otra prioridad"
        try await wait("nueva prioridad") { app.canSend }
        XCTAssertEqual(app.timer, Focus(minutes: app.focus.minutes))
        app.focus = .focus
        try await wait("restaurar prioridades") { app.canSend }
        app.select(.note)
        try await snapshot("Nota")
        app.note.body = String(repeating: "x", count: 400)
        try await wait("validación de texto") { app.previewError != nil }
        XCTAssertFalse(app.canSend)
        app.note = .note
        try await wait("recuperación del borrador") { app.canSend }
        let frame = try XCTUnwrap(app.frame)
        app.select(.photo)
        app.photo.photo = try frame.png()
        try await snapshot("Foto")
        XCTAssertEqual(app.displayedProfile, .gray)
        app.select(.almanac)
    }

    func testDeviceReadback() async throws {
        let app = TintaApp.workspace
        app.devices.discover()
        guard !app.devices.counts.isEmpty else { throw XCTSkip("Sin pantallas respaldadas.") }
        for profile in [Profile.color, .mono] where app.devices.usable(profile.model) {
            app.select(profile == .color ? .almanac : .focus)
            app.chooseProfile(profile)
            try await wait("borrador") { app.canSend }
            app.inspectUSB()
            try await wait("lectura", seconds: 60) { !app.busy }
            XCTAssertNil(app.problem)
            let image = try XCTUnwrap(app.live)
            let status = try XCTUnwrap(app.devices.statuses[profile.model])
            XCTAssertTrue(status.healthy)
            XCTAssertEqual(Update.crc(Data(image.bytes)), status.crc)
            // The live panel can contain personal data. Don't attach a readback.
            app.live = nil
        }
    }
}
#endif
