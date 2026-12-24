import Foundation

/// One acknowledged GATT write at a time. The first read checks model and protocol
/// before sending anything. A completed write is not proof that e-paper finished.
public struct RadioTransfer: Sendable {
    public enum Step: Equatable, Sendable {
        case write(Data)
        case readAfterPaint
        case complete
    }

    public static let characteristic = "CD14734D-C494-42A5-B458-A9D11BF11A33"
    public static func service(for profile: Profile) -> String {
        "CD14734D-C494-42A5-B458-A9D11BF11A" + (profile == .color ? "32" : "31")
    }

    public let update: Update
    public private(set) var acknowledged = 0
    public var fraction: Double { Double(acknowledged) / Double(update.payload.count) }
    private let limit: Int
    private var pending = 0
    private enum Stage { case identify, header, content, paint, finished }
    private var stage: Stage = .identify

    public init(_ update: Update, mtuPayload: Int) throws {
        guard mtuPayload >= update.header.count else {
            throw InkError.invalid("Este enlace no admite la cabecera de 16 bytes.")
        }
        self.update = update
        limit = min(mtuPayload, 240)
    }

    public mutating func read(_ value: Data) throws -> Step {
        let bytes = Array(value)
        guard bytes.count == 8, bytes[0] == 1, bytes[1] == (update.profile == .color ? 2 : 1),
              bytes[3] == 0 else {
            throw InkError.invalid("La pantalla no corresponde al modelo o a la versión de Tinta.")
        }
        switch (stage, bytes[2]) {
        case (.identify, 0):
            stage = .header
            return .write(update.header)
        case (.paint, 2):
            return .readAfterPaint
        case (.paint, 3):
            let checksum = bytes[4...].reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            guard checksum == update.checksum else {
                throw InkError.invalid("La suma de control de la página no coincide.")
            }
            stage = .finished
            return .complete
        case (_, 4):
            throw InkError.invalid("La pantalla no pudo guardar o dibujar la página.")
        default:
            throw InkError.invalid("La pantalla está ocupada. Vuelve a activar el emparejamiento.")
        }
    }

    public mutating func didWrite() throws -> Step {
        guard stage == .header || stage == .content else {
            throw InkError.invalid("Confirmación Bluetooth fuera de orden.")
        }
        acknowledged += pending
        guard acknowledged < update.payload.count else {
            stage = .paint
            pending = 0
            return .readAfterPaint
        }
        stage = .content
        pending = min(limit, update.payload.count - acknowledged)
        return .write(update.payload.subdata(in: acknowledged..<(acknowledged + pending)))
    }
}
