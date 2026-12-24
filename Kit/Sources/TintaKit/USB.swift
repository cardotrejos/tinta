#if os(macOS)
import Darwin
import Foundation
import IOKit
import IOKit.serial
import TintaPaper

/// The firmware installer records the model and the USB serial locally. Match
/// both before opening a port so other projects on the same hub stay untouched.
public struct USBBoard: Identifiable, Sendable, Equatable {
    public let model: String
    public let port: String
    public var id: String { port }
    private let identity: String
    private static let io = DispatchQueue(label: "studio.tinta.usb", qos: .userInitiated)
    private struct Manifest: Decodable { let model: String; let usb: String }

    private static func knownDevices() -> [String:String] {
        let files = FileManager.default
        guard let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
              let folders = try? files.contentsOfDirectory(at: support.appending(path: "Tinta"),
                  includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return [:] }
        var result = [String:String]()
        // Accept the original Spanish backup prefix for existing installations.
        for folder in folders where ["Backup-", "Respaldo-"].contains(where: folder.lastPathComponent.hasPrefix) {
            for model in ["note4", "note4c"] {
                guard let data = try? Data(contentsOf: folder.appending(path: "\(model)/manifest.json")),
                      let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
                      manifest.model == model, !manifest.usb.isEmpty else { continue }
                result[manifest.usb] = model.uppercased()
            }
        }
        return result
    }

    public static func connected() -> [Self] {
        let known = knownDevices()
        guard !known.isEmpty else { return [] }
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching(kIOSerialBSDServiceValue),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var boards = [Self]()
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            defer { IOObjectRelease(service) }
            func value(_ key: String) -> AnyObject? {
                IORegistryEntrySearchCFProperty(service, kIOServicePlane, key as CFString,
                    kCFAllocatorDefault, IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents))
            }
            guard let port = value(kIOCalloutDeviceKey) as? String, port.hasPrefix("/dev/cu.usbmodem"),
                  (value("idVendor") as? NSNumber)?.intValue == 0x303a,
                  (value("idProduct") as? NSNumber)?.intValue == 0x1001,
                  let serial = value("USB Serial Number") as? String else { continue }
            let id = serial.lowercased().replacingOccurrences(of: ":", with: "")
            if let model = known[id] { boards.append(Self(model: model, port: port, identity: id)) }
        }
        return boards.sorted { $0.model < $1.model }
    }

    private func perform<T: Sendable>(_ action: @escaping @Sendable (SerialPort, BoardStatus) throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            Self.io.async {
                continuation.resume(with: Result {
                    guard Self.connected().contains(self) else { throw InkError.invalid("Reconnect \(model).") }
                    let link = try SerialPort(path: port)
                    defer { link.close() }
                    let status = try link.status(for: model)
                    return try action(link, status)
                })
            }
        }
    }

    public func status() async throws -> BoardStatus { try await perform { _, status in status } }

    public func setClock() async throws -> BoardStatus {
        try await perform { link, _ in
            let answer = try link.call("TINTA CLOCK \(Update.localSeconds())")
            guard answer == "OK RTC" || answer == "OK SOFT" else { throw InkError.invalid(answer) }
            return try link.status(for: model)
        }
    }

    @discardableResult public func press(_ key: PanelKey) async throws -> BoardStatus {
        try await perform { link, _ in
            try link.status(for: model, command: "TINTA KEY \(key.rawValue)")
        }
    }

    public func snapshot() async throws -> Frame {
        try await perform { link, _ in try link.frame(model: model) }
    }

    /// Compare a time transition, state machine and virtual 400 × 300 page,
    /// leaving both the display and the saved user data untouched.
    public func verify(seeds: [UInt32]) async throws -> Int {
        try await perform { link, status in
            guard status.fields["engine"] == "blood" else {
                throw InkError.invalid("Install Tinta firmware with the Blood engine.")
            }
            for seed in seeds {
                var pixels = [UInt8](repeating: 255, count: 15000)
                let state = paper_sample(&pixels, pixels.count, seed)
                let plate = paper_plate(paper_day(seed))
                let expected = String(format: "SAMPLE %08x %08x %u", state, Update.crc(Data(pixels)), plate)
                let actual = try link.call("TINTA TEST \(seed)")
                guard state != UInt32.max, actual == expected else {
                    throw InkError.invalid("Mismatch on \(model) for seed \(seed). Mac \(expected), display \(actual).")
                }
            }
            return seeds.count
        }
    }

    public func send(_ update: Update) async throws -> PageReceipt {
        guard model == update.profile.model else { throw InkError.invalid("Wrong display model.") }
        return try await perform { link, status in
            guard status.fields["ble"] != "1" else { throw InkError.invalid("Press the center button to close Bluetooth.") }
            try link.write(Data("TINTA SEND\n".utf8) + update.header)
            guard try link.response() == "READY" else { throw InkError.invalid("Header rejected.") }
            try link.write(update.payload)
            let receipt = try link.response()
            guard receipt == String(format: "SHOWN %08x",update.checksum) else {
                throw InkError.invalid("The display did not confirm the page.")
            }
            let raw = try Frame(panel: update.profile.panel, packed: Array(update.payload))
            // A clock tick or physical button can change the page during readback.
            for _ in 0..<2 {
                let after = try link.status(for: model)
                guard after.healthy else { throw InkError.invalid("Check the panel or storage on \(model).") }
                let expected: Frame
                if update.header[3] == 1 {
                    guard after.mode == "focus", after.baseCRC == update.checksum, let focus = after.focus else {
                        throw InkError.invalid("The display did not enter focus mode.")
                    }
                    expected = try focus.overlay(raw)
                } else { expected = raw }
                if try link.frame(model: model) == expected {
                    return PageReceipt(model: model, crc: update.checksum, bytes: update.payload.count,
                                       clockValid: after.clockValid, status: after)
                }
            }
            throw InkError.invalid("The USB readback differs from the preview.")
        }
    }
}

private final class SerialPort {
    private let fd: Int32
    private var original = termios()
    private var buffer = Data()
    private static let second: UInt64 = 1_000_000_000

    init(path: String) throws {
        fd = Darwin.open(path, O_NOCTTY | O_RDWR | O_NONBLOCK)
        guard fd >= 0 else { throw InkError.invalid("USB port unavailable.") }
        guard tcgetattr(fd,&original) == 0, ioctl(fd,TIOCEXCL) == 0 else {
            Darwin.close(fd)
            throw InkError.invalid("The USB port is busy.")
        }
        var raw = original
        cfmakeraw(&raw)
        raw.c_cflag &= ~tcflag_t(HUPCL)
        raw.c_cflag |= tcflag_t(CLOCAL | CREAD)
        guard cfsetspeed(&raw,speed_t(B115200)) == 0, tcsetattr(fd,TCSANOW,&raw) == 0 else {
            Darwin.close(fd)
            throw InkError.invalid("Could not configure USB.")
        }
        usleep(250_000)
        tcflush(fd,TCIFLUSH)
    }

    func close() {
        original.c_cflag &= ~tcflag_t(HUPCL)
        tcsetattr(fd,TCSANOW,&original)
        Darwin.close(fd)
    }

    private func wait(_ event: Int32, until end: UInt64) throws {
        var p = pollfd(fd: fd, events: Int16(event), revents: 0)
        while true {
            let now = DispatchTime.now().uptimeNanoseconds
            guard now < end else { throw InkError.invalid("The display took too long to respond.") }
            let result = poll(&p,1,Int32((end - now) / 1_000_000) + 1)
            if result == -1 && errno == EINTR { continue }
            guard result > 0 else { throw InkError.invalid("No USB response. Check the cable and firmware.") }
            guard p.revents & Int16(event) != 0 else { throw InkError.invalid("Display disconnected.") }
            return
        }
    }

    func write(_ data: Data) throws {
        let end = DispatchTime.now().uptimeNanoseconds + 12 * Self.second
        try data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            var i = 0
            while i < data.count {
                try wait(POLLOUT,until:end)
                let n = Darwin.write(fd, base.advanced(by:i), data.count - i)
                if n < 0 && (errno == EINTR || errno == EAGAIN) { continue }
                guard n > 0 else { throw InkError.invalid("USB write failed.") }
                i += n
            }
        }
    }

    private func receive(until end: UInt64) throws {
        var block = [UInt8](repeating: 0, count: 4096)
        while true {
            try wait(POLLIN,until:end)
            let n = Darwin.read(fd, &block, block.count)
            if n < 0 && (errno == EINTR || errno == EAGAIN) { continue }
            guard n > 0 else { throw InkError.invalid("USB read failed.") }
            buffer.append(contentsOf:block.prefix(n))
            return
        }
    }

    func response() throws -> String {
        let end = DispatchTime.now().uptimeNanoseconds + 50 * Self.second
        while true {
            // A FRAME header and the first pixels can arrive in the same USB packet.
            if let index = buffer.prefix(1024).firstIndex(of: 10) {
                let line = String(decoding:buffer[..<index],as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
                buffer.removeSubrange(...index)
                if line.hasPrefix("ERR ") { throw InkError.invalid("Tinta rejected the command (\(line.dropFirst(4))).") }
                return line
            }
            guard buffer.count < 1024 else { throw InkError.invalid("USB response too long.") }
            try receive(until:end)
        }
    }

    func call(_ command: String) throws -> String {
        try write(Data((command + "\n").utf8))
        return try response()
    }

    func status(for model: String, command: String = "TINTA?") throws -> BoardStatus {
        let s = try BoardStatus(call(command))
        guard s.model == model else { throw InkError.invalid("The connected model does not match the backup.") }
        return s
    }

    func frame(model: String) throws -> Frame {
        let row = try call("TINTA READ").split(separator:" ")
        guard row.count == 4, row[0] == "FRAME", let bits = UInt8(row[1]),
              let profile = Profile.allCases.first(where: { $0.model == model && $0.panel.bits == bits }),
              let size = Int(row[2]), size == profile.panel.byteCount, let crc = UInt32(row[3],radix:16)
        else { throw InkError.invalid("Unknown readback format.") }
        let end = DispatchTime.now().uptimeNanoseconds + 12 * Self.second
        while buffer.count < size { try receive(until:end) }
        let data = Data(buffer.prefix(size))
        buffer.removeFirst(size)
        guard Update.crc(data) == crc else { throw InkError.invalid("Incomplete frame data.") }
        return try Frame(panel: profile.panel, packed: Array(data))
    }
}
#endif
