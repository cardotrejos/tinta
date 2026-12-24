import Foundation
import Observation
import TintaKit

@MainActor @Observable
final class Devices {
    private(set) var counts: [String:Int] = [:]
    var statuses: [String:BoardStatus] = [:]
    #if os(macOS)
    private(set) var boards: [USBBoard] = []
    #endif

    func discover() {
        #if os(macOS)
        if ProcessInfo.processInfo.arguments.contains("--ui-test"),
           !ProcessInfo.processInfo.arguments.contains("--use-usb") { return }
        let list = USBBoard.connected()
        if list != boards {
            statuses.removeAll()
            boards = list
            counts = Dictionary(grouping: list, by: \.model).mapValues(\.count)
        }
        #endif
    }

    func usable(_ model: String) -> Bool { counts[model] == 1 }
    func label(_ model: String) -> String {
        switch counts[model] ?? 0 {
        case 1: return "USB conectado"
        case 2...: return "Varios por USB"
        default: return "Sin cable"
        }
    }

    #if os(macOS)
    func board(_ model: String) throws -> USBBoard {
        discover()
        guard usable(model), let board = boards.first(where: { $0.model == model }) else {
            throw InkError.invalid("Conecta un solo \(model) con el firmware de Tinta y su respaldo en este Mac.")
        }
        return board
    }
    #endif
}

#if os(macOS)
extension Studio {
    func useCable(_ label: String, action: @escaping @MainActor (USBBoard) async throws -> Void) {
        guard !busy else { return }
        let model = profile.model
        message = nil
        loading = label
        Task {
            defer { loading = nil }
            do { try await action(devices.board(model)) }
            catch {
                problem = error.localizedDescription
                devices.discover()
            }
        }
    }

    func sendUSB() {
        do {
            let update = try makeUpdate()
            useCable("Enviando y comprobando la página…") { [self] board in
                let result = try await board.send(update)
                devices.statuses[board.model] = result.status
                if let status = result.status, status.mode == "focus", let state = status.focus {
                    timer = state
                    refreshAfterSend()
                }
                message = result.clockValid ? "Página leída y verificada en \(board.model)." :
                    "Página verificada. El dispositivo no confirmó el reloj."
            }
        } catch { problem = error.localizedDescription }
    }

    func inspectUSB(_ key: PanelKey? = nil) {
        useCable(key == nil ? "Leyendo la pantalla…" : "Actualizando la tinta…") { [self] board in
            var status: BoardStatus
            if let key { status = try await board.press(key) }
            else { status = try await board.status() }
            guard status.healthy, status.mode != "pair" else {
                throw InkError.invalid(status.mode == "pair" ? "Cierra Bluetooth con el botón central." :
                    "Revisa el panel y la memoria de \(board.model).")
            }
            for _ in 0..<2 {
                let image = try await board.snapshot()
                if status.crc == Update.crc(Data(image.bytes)) {
                    devices.statuses[board.model] = status
                    live = image
                    return
                }
                status = try await board.status()
            }
            throw InkError.invalid("La pantalla cambió durante la lectura. Vuelve a leerla.")
        }
    }

    func setClock() {
        useCable("Sincronizando el reloj…") { [self] board in
            let status = try await board.setClock()
            devices.statuses[board.model] = status
            live = nil
            message = status.clockValid ? "Reloj sincronizado con el Mac." : "Se ajustó la hora. Revisa el reloj del panel."
        }
    }

    func verifyUSB() {
        useCable("Comparando 100 dibujos con Blood…") { [self] board in
            let count = try await board.verify(seeds: Array(0..<100))
            message = "\(count) pruebas de Blood pasaron en \(board.model)."
        }
    }
}
#endif
