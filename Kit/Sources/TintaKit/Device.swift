import Foundation

public enum PanelKey: String, Sendable {
    case up = "UP", down = "DOWN", center = "OK", mark = "HOLD", reset = "RESET"
    case home = "HOME", secondary = "SECONDARY", pair = "PAIR"
}

public struct BoardStatus: Sendable {
    public let model: String
    public let fields: [String: String]
    public var clockValid: Bool { fields["rtc"] == "1" }
    public var mode: String { fields["mode"] ?? "" }
    public var index: Int? { fields["plate"].flatMap(Int.init).map { $0 - 1 } }
    public var crc: UInt32? { fields["crc"].flatMap { UInt32($0, radix: 16) } }
    public var baseCRC: UInt32? { fields["base"].flatMap { UInt32($0, radix: 16) } }
    public var healthy: Bool { fields["panel"] == "0" && fields["store"] == "0" }
    public var focus: Focus? {
        guard model == Profile.mono.model,
              let minutes = fields["minutes"].flatMap(Int.init),
              let selected = fields["selected"].flatMap(Int.init),
              let checked = fields["done"].flatMap(UInt8.init),
              let remaining = fields["remaining"].flatMap(Int.init),
              let sessions = fields["sessions"].flatMap(Int.init) else { return nil }
        return try? Focus(minutes: minutes, selected: selected, checked: checked, remaining: remaining,
                          sessions: sessions, running: fields["running"] == "1")
    }

    public init(_ line: String) throws {
        let parts = line.split(separator: " ")
        guard parts.count > 3, parts[0] == "TINTA", parts[1] == "1",
              ["NOTE4","NOTE4C"].contains(String(parts[2])) else {
            throw InkError.invalid("No se reconoce el firmware Tinta en esta conexión.")
        }
        model = String(parts[2])
        var values = [String:String]()
        for field in parts.dropFirst(3) {
            let entry = field.split(separator:"=",maxSplits:1)
            guard entry.count == 2, values.updateValue(String(entry[1]),forKey:String(entry[0])) == nil else {
                throw InkError.invalid("Respuesta USB incompleta.")
            }
        }
        guard let bits = values["bits"].flatMap(Int.init),
              bits == 0 || (model == "NOTE4C" ? bits == 2 : bits == 1 || bits == 4),
              let mode = values["mode"], ["focus","daily","browse","image","pair"].contains(mode) else {
            throw InkError.invalid("La pantalla informó un formato inesperado.")
        }
        fields = values
    }
}

public struct PageReceipt: Sendable {
    public let model: String
    public let crc: UInt32
    public let bytes: Int
    public let clockValid: Bool
    public let status: BoardStatus?
    public init(model: String, crc: UInt32, bytes: Int, clockValid: Bool, status: BoardStatus?) {
        self.model = model
        self.crc = crc
        self.bytes = bytes
        self.clockValid = clockValid
        self.status = status
    }
}
