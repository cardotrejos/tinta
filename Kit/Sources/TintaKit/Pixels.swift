import CoreGraphics
import Foundation
import ImageIO
import TintaPixels
import UniformTypeIdentifiers

public enum InkError: LocalizedError {
    case invalid(String)
    public var errorDescription: String? {
        switch self { case let .invalid(message): return message }
    }
}

/// RGB triples must be ordered by the codes a driver expects on its data bus.
public struct Panel: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public let bits: UInt8
    public let palette: [UInt8]
    public let byteCount: Int

    public init(width: Int, height: Int, bits: UInt8, palette: [UInt8]) throws {
        guard (1...4096).contains(width), (1...4096).contains(height), [1,2,4].contains(bits),
              palette.count == 3 << bits else { throw InkError.invalid("Tamaño o paleta inválidos.") }
        self.width = width
        self.height = height
        self.bits = bits
        self.palette = palette
        let n = tinta_size(UInt64(width), UInt64(height), bits)
        guard n > 0, blood_last_trap_code() == 0 else { throw InkError.invalid("Formato de panel inválido.") }
        self.byteCount = Int(n)
    }

    public static let note4 = try! Panel(width: 400, height: 300, bits: 1,
                                         palette: [0,0,0, 255,255,255])
    public static let note4Gray = try! Panel(width: 400, height: 300, bits: 4,
        palette: (0...15).flatMap { [UInt8](repeating: UInt8($0 * 17), count: 3) })
    public static let note4C = try! Panel(width: 400, height: 300, bits: 2,
                                          palette: [0,0,0, 255,255,255, 255,255,0, 255,0,0])
}

public enum Profile: String, CaseIterable, Identifiable, Codable, Sendable {
    case mono = "note4", gray = "gray16", color = "note4c"
    public var id: String { rawValue }
    public var model: String { self == .color ? "NOTE4C" : "NOTE4" }
    public var panel: Panel {
        switch self { case .mono: .note4; case .gray: .note4Gray; case .color: .note4C }
    }
    public var title: String {
        switch self { case .mono: "Blanco y negro"; case .gray: "16 grises"; case .color: "Cuatro tintas" }
    }
}

public struct Frame: Sendable, Equatable {
    public let panel: Panel
    public let bytes: [UInt8]

    public init(panel: Panel, packed: [UInt8]) throws {
        guard packed.count == panel.byteCount else { throw InkError.invalid("La imagen está incompleta.") }
        self.panel = panel
        self.bytes = packed
    }

    public init(panel: Panel, rgba: [UInt8], dither: Bool = false) throws {
        guard rgba.count == panel.width * panel.height * 4 else {
            throw InkError.invalid("Se esperaban \(panel.width) × \(panel.height) píxeles RGBA.")
        }
        var buffer = [UInt8](repeating: 0, count: panel.byteCount)
        let written = tinta_render(UInt64(panel.width), UInt64(panel.height), panel.bits,
            dither ? 1 : 0, panel.palette, panel.palette.count, rgba, rgba.count, &buffer, panel.byteCount)
        guard written == panel.byteCount, blood_last_trap_code() == 0 else {
            throw InkError.invalid("Blood no pudo convertir la imagen.")
        }
        try self.init(panel: panel, packed: buffer)
    }

    public func rgba() throws -> [UInt8] {
        let count = panel.width * panel.height * 4
        var out = [UInt8](repeating: 0, count: count)
        let written = tinta_unpack(UInt64(panel.width), UInt64(panel.height), panel.bits,
            panel.palette, panel.palette.count, bytes, bytes.count, &out, count)
        guard written == count, blood_last_trap_code() == 0 else {
            throw InkError.invalid("No se pudo leer el cuadro.")
        }
        return out
    }

    /// A partial update is only meaningful if the driver still holds the previous 1-bit frame.
    public func damage(from base: Frame) throws -> CGRect? {
        guard panel == base.panel, panel.bits == 1 else {
            throw InkError.invalid("El refresco parcial requiere dos cuadros monocromos del mismo panel.")
        }
        var rect = [UInt32](repeating: 0, count: 4)
        let status = tinta_damage(UInt64(panel.width), UInt64(panel.height),
            base.bytes, base.bytes.count, bytes, bytes.count, &rect, 4)
        guard status != 0, blood_last_trap_code() == 0 else {
            throw InkError.invalid("No se pudo calcular el área modificada.")
        }
        if status == 1 { return nil }
        return CGRect(x: Int(rect[0]), y: Int(rect[1]), width: Int(rect[2]), height: Int(rect[3]))
    }

    public func image() throws -> CGImage {
        try Raster.image(rgba: rgba(), width: panel.width, height: panel.height)
    }
    public func png() throws -> Data { try Raster.png(image()) }
}

public enum Raster {
    static let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
    public static func image(rgba: [UInt8], width: Int = 400, height: Int = 300) throws -> CGImage {
        guard (1...4096).contains(width), (1...4096).contains(height), rgba.count == width * height * 4,
              let provider = CGDataProvider(data: Data(rgba) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                  bytesPerRow: width * 4, space: rgb, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw InkError.invalid("Imagen RGBA inválida.") }
        return image
    }

    public static func png(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw InkError.invalid("No se pudo crear el PNG.") }
        CGImageDestinationAddImage(writer, image, nil)
        guard CGImageDestinationFinalize(writer) else { throw InkError.invalid("No se pudo guardar el PNG.") }
        return data as Data
    }
}
