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
        case 1: return "USB connected"
        case 2...: return "Multiple on USB"
        default: return "USB disconnected"
        }
    }

    #if os(macOS)
    func board(_ model: String) throws -> USBBoard {
        discover()
        guard usable(model), let board = boards.first(where: { $0.model == model }) else {
            throw InkError.invalid("Connect one \(model) running Tinta with a backup on this Mac.")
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
            useCable("Sending and verifying the page…") { [self] board in
                let result = try await board.send(update)
                devices.statuses[board.model] = result.status
                if let status = result.status, status.mode == "focus", let state = status.focus {
                    timer = state
                    refreshAfterSend()
                }
                message = result.clockValid ? "Read back and verified on \(board.model)." :
                    "Page verified. The display did not confirm the clock."
            }
        } catch { problem = error.localizedDescription }
    }

    func inspectUSB(_ key: PanelKey? = nil) {
        useCable(key == nil ? "Reading the display…" : "Refreshing the display…") { [self] board in
            var status: BoardStatus
            if let key { status = try await board.press(key) }
            else { status = try await board.status() }
            guard status.healthy, status.mode != "pair" else {
                throw InkError.invalid(status.mode == "pair" ? "Press the center button to close Bluetooth." :
                    "Check the panel and storage on \(board.model).")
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
            throw InkError.invalid("The display changed during readback. Read it again.")
        }
    }

    func setClock() {
        useCable("Syncing the clock…") { [self] board in
            let status = try await board.setClock()
            devices.statuses[board.model] = status
            live = nil
            message = status.clockValid ? "Clock synced with your Mac." : "Time set. Check the display clock."
        }
    }

    func verifyUSB() {
        useCable("Comparing 100 frames with Blood…") { [self] board in
            let count = try await board.verify(seeds: Array(0..<100))
            message = "\(count) Blood tests passed on \(board.model)."
        }
    }
}
#endif
