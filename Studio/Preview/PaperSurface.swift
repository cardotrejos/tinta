import SwiftUI
import Metal
import ZeroKitCore
import TintaKit
#if os(macOS)
import ZeroKitMac
private typealias MetalCanvas = ZeroKitCanvasView
#else
import ZeroKitIOS
private typealias MetalCanvas = ZeroKitIOSCanvasView
#endif

/// A single unwarped 400 × 300 texture, built from the same packed pixels used
/// by the panel. The hit map follows the print layout in TintaKit.Scene.
@MainActor
final class PaperController {
    struct Zone: Equatable {
        let name: String
        let area: CGRect
        let label: String
    }
    private var previous: Frame?
    private var texture: MTLTexture?
    private var zones: [Zone] = []
    private var action: ((String) -> Void)?

    func set(_ surface: PaperSurface, device: MTLDevice) -> Bool {
        action = surface.action
        let changedHits = zones != surface.zones
        zones = surface.zones
        if previous == surface.frame && texture != nil { return changedHits }
        let frame = surface.frame
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,
            width: frame.panel.width, height: frame.panel.height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = [.shaderRead]
        guard let next = device.makeTexture(descriptor: descriptor), let rgba = try? frame.rgba() else { return false }
        rgba.withUnsafeBytes { buffer in
            if let address = buffer.baseAddress {
                next.replace(region: MTLRegionMake2D(0,0,next.width,next.height), mipmapLevel: 0,
                             withBytes: address, bytesPerRow: next.width * 4)
            }
        }
        previous = frame
        texture = next
        return true
    }

    private func draw(_ ctx: RenderContext, _ size: CGSize) {
        guard let texture, size.width > 0, size.height > 0 else { return }
        ctx.backdrop.style = BackdropStyle.solid.rawValue
        ctx.addCard(CGRect(origin: .zero, size: size), radiusPt: 0, border: .zero, borderWidthPt: 0,
                    tint: .zero, shadowStrength: 0, rgbaTexture: texture, uvRectOverride: SIMD4(0,0,1,1))
        let fit = CGAffineTransform(scaleX: size.width / 400, y: size.height / 300)
        for zone in zones {
            ctx.registerHit(HitRegion(id: zone.name, rectPt: zone.area.applying(fit),
                                      role: .button, label: zone.label, cursor: .pointingHand))
        }
    }
}

#if os(macOS)
extension PaperController: ZeroKitPageController {
    func step(dt: Float, viewportPt: CGSize, now: CFTimeInterval) -> Bool { false }
    func buildScene(ctx: RenderContext, viewportPt: CGSize, scale: Float, isLightMode: Bool,
                    hoveredID: String?, focusedID: String?, pointerPt: CGPoint?) { draw(ctx, viewportPt) }
    func handleAction(id: String, pointPt: CGPoint, modifiers: KeyModifiers, clickCount: Int) { action?(id) }
}
#else
extension PaperController: ZeroKitIOSPageController {
    func step(dt: Float, viewportPt: CGSize, safeArea: UIEdgeInsets, now: CFTimeInterval) -> Bool { false }
    func buildScene(ctx: RenderContext, viewportPt: CGSize, safeArea: UIEdgeInsets, scale: Float,
                    isLightMode: Bool, activeTouchPt: CGPoint?, pressedID: String?) { draw(ctx, viewportPt) }
    func handleTap(id: String, pointPt: CGPoint) { action?(id) }
}
#endif

@MainActor
struct PaperSurface {
    let frame: Frame
    let zones: [PaperController.Zone]
    let action: (String) -> Void

    func makeCoordinator() -> PaperController { PaperController() }

    private func makeCanvas(_ controller: PaperController) -> MetalCanvas? {
        guard let device = MTLCreateSystemDefaultDevice(),
              let canvas = try? MetalCanvas(frame: CGRect(x: 0, y: 0, width: 400, height: 300), device: device),
              controller.set(self, device: device) else { return nil }
        canvas.followSystemAppearance = false
        canvas.isLightMode = true
        canvas.controller = controller
        canvas.requestRender()
        return canvas
    }

    private func update(_ canvas: MetalCanvas, controller: PaperController) {
        guard controller.set(self, device: canvas.compositor.device) else { return }
        #if os(macOS)
        // The display link can sleep while our window is inactive. A changed
        // page must also reach the surface without a hover or another edit.
        let transaction = canvas.metalLayer.presentsWithTransaction
        canvas.metalLayer.presentsWithTransaction = true
        defer { canvas.metalLayer.presentsWithTransaction = transaction }
        if !canvas.renderNowSynchronously() { canvas.requestRender(immediateWake: true) }
        #else
        canvas.requestRender()
        #endif
    }
}

#if os(macOS)
extension PaperSurface: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        if let canvas = makeCanvas(context.coordinator) { return canvas }
        let plain = NSImageView()
        plain.imageScaling = .scaleProportionallyUpOrDown
        return plain
    }
    func updateNSView(_ view: NSView, context: Context) {
        if let canvas = view as? MetalCanvas { update(canvas, controller: context.coordinator) }
        else if let plain = view as? NSImageView, let cg = try? frame.image() {
            plain.image = NSImage(cgImage: cg, size: .zero)
        }
    }
}
#else
extension PaperSurface: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        if let canvas = makeCanvas(context.coordinator) { return canvas }
        let plain = UIImageView()
        plain.contentMode = .scaleAspectFit
        return plain
    }
    func updateUIView(_ view: UIView, context: Context) {
        if let canvas = view as? MetalCanvas { update(canvas, controller: context.coordinator) }
        else if let plain = view as? UIImageView, let cg = try? frame.image() { plain.image = UIImage(cgImage: cg) }
    }
}
#endif
