import Foundation
import zlib
import TintaPaper

/// One complete update. Both transports use the same 16-byte header and payload.
/// Local wall seconds keep an offline RTC useful on devices with no time zone library.
public struct Update: Sendable {
    public let profile: Profile
    public let header: Data
    public let payload: Data
    public let checksum: UInt32

    public static func localSeconds(_ date: Date = Date(), zone: TimeZone = .current) -> UInt32 {
        let t = Int(date.timeIntervalSince1970) + zone.secondsFromGMT(for: date)
        return UInt32(clamping: t)
    }

    public static func crc(_ data: Data) -> UInt32 {
        data.withUnsafeBytes { raw in
            UInt32(truncatingIfNeeded: crc32(0, raw.bindMemory(to: UInt8.self).baseAddress, UInt32(raw.count)))
        }
    }

    public init(scene: Scene, profile: Profile, pin: Bool = false, now: UInt32 = Update.localSeconds()) throws {
        try self.init(frame: scene.base(for: profile), profile: profile,
                      minutes: scene.kind == .focus ? scene.minutes : 0, pin: pin, now: now)
    }
    public init(frame: Frame, profile: Profile, minutes: Int = 0, pin: Bool = false,
                now: UInt32 = Update.localSeconds()) throws {
        guard frame.panel == profile.panel, (0...90).contains(minutes), minutes == 0 || profile == .mono else {
            throw InkError.invalid("Perfil incompatible con el contenido.")
        }
        self.profile = profile
        payload = Data(frame.bytes)
        checksum = Self.crc(payload)
        var bytes = Data([0x54,0x49,1,minutes > 0 ? 1:0,frame.panel.bits,UInt8(minutes),
                          (profile == .color && pin) ? 1 : 0,0])
        for field in [now,checksum] { withUnsafeBytes(of: field.littleEndian) { bytes.append(contentsOf: $0) } }
        let size = bytes.withUnsafeBytes { raw in
            paper_size(raw.bindMemory(to: UInt8.self).baseAddress, raw.count, profile == .color ? 2 : 1)
        }
        guard size == payload.count else {
            throw InkError.invalid("La cabecera no coincide con el formato o la fecha del dispositivo.")
        }
        header = bytes
    }
}
