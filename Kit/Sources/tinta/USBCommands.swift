#if os(macOS)
import Foundation
import TintaKit

func runUSB(_ args: [String]) async throws {
    let boards = USBBoard.connected()
    guard !boards.isEmpty else {
        throw InkError.invalid("No se encontró una pantalla respaldada. Revisa el cable y el manifiesto de Tinta.")
    }
    func find(_ model: String) throws -> USBBoard {
        let matches = boards.filter { $0.model == model.uppercased() }
        guard matches.count == 1 else { throw InkError.invalid("Conecta un solo \(model.uppercased()).") }
        return matches[0]
    }
    func describe(_ status: BoardStatus) {
        print(status.model, status.fields.keys.sorted().map { "\($0)=\(status.fields[$0] ?? "")" }.joined(separator: " "))
    }
    if args == ["status"] {
        for board in boards { describe(try await board.status()) }
        return
    }
    if args.first == "verify", args.count <= 2 {
        let selected = try args.count == 2 ? [find(args[1])] : boards
        let six: UInt32 = 20811 * 86400 + 21600
        let seeds: [UInt32] = Array(0..<90) +
            [21599,21600,six-1,six,six+1,six+86400,six+31*86400,six+32*86400,0x80000000,UInt32.max]
        for board in selected {
            let count = try await board.verify(seeds:seeds)
            print("\(board.model) · \(count) casos de temporizador, página y dibujo idénticos en Mac y ESP32-S3.")
        }
        return
    }
    if args.first == "send" && (args.count == 3 || (args.count == 4 && args[3] == "--pin")) {
        let (scene,profile) = try load(args[1],args[2])
        let board = try find(profile.model)
        let receipt = try await board.send(Update(scene:scene,profile:profile,pin:args.count == 4))
        print("\(receipt.model) · \(receipt.bytes) bytes verificados · CRC \(String(format:"%08x",receipt.crc))")
        return
    }
    guard args.count >= 2 else { throw InkError.invalid(help) }
    let board = try find(args[0])
    switch (args[1],args.count) {
    case ("clock",2): describe(try await board.setClock())
    case ("read",3): try await write(board.snapshot().png(),args[2])
    case ("key",3):
        guard let key = PanelKey(rawValue:args[2].uppercased()) else { throw InkError.invalid(help) }
        describe(try await board.press(key))
    default: throw InkError.invalid(help)
    }
}
#endif
