import Foundation
import CoreGraphics
import CoreText
import ImageIO
import TintaPaper

/// The same Blood state machine draws the Mac canvas and the physical display.
public struct Focus: Equatable, Sendable {
    public enum Action: UInt32, Sendable { case previous = 1, next, play, check, reset }
    private var word: UInt32
    public let minutes: Int
    public init(minutes: Int = 25, selected: Int = 0, checked: UInt8 = 0) {
        self.minutes = max(1, min(90, minutes))
        word = paper_focus(0, UInt32(self.minutes), 0, 0)
        word |= UInt32(max(0, min(2, selected))) << 13 | UInt32(checked & 7) << 15
    }

    public init(minutes: Int, selected: Int, checked: UInt8, remaining: Int,
                sessions: Int, running: Bool) throws {
        guard (1...90).contains(minutes), (0...2).contains(selected), checked <= 7,
              (0...(minutes*60)).contains(remaining), (0...99).contains(sessions),
              remaining > 0 || !running else { throw InkError.invalid("Invalid focus state.") }
        self.minutes = minutes
        word = UInt32(remaining) | UInt32(selected) << 13 | UInt32(checked) << 15
        word |= UInt32(sessions) << 18 | (running ? 1 << 25 : 0)
    }
    public var selected: Int { Int(word >> 13 & 3) }
    public var checked: UInt8 { UInt8(word >> 15 & 7) }
    public var remaining: Int { Int(word & 8191) }
    public var sessions: Int { Int(word >> 18 & 127) }
    public var isRunning: Bool { word & (1 << 25) != 0 }
    public mutating func press(_ action: Action) {
        word = paper_focus(word, UInt32(minutes), action.rawValue, 0)
    }
    @discardableResult public mutating func tick(seconds: UInt32) -> Bool {
        let old = (remaining + 59) / 60
        word = paper_focus(word, UInt32(minutes), 6, seconds)
        return (remaining + 59) / 60 != old
    }
    public func overlay(_ base: Frame) throws -> Frame {
        var bytes = base.bytes
        guard base.panel == .note4, paper_draw(&bytes, 15000, word, UInt32(minutes)) == 1,
              engine_last_trap_code() == 0 else {
            throw InkError.invalid("Interactive focus requires black and white.")
        }
        return try Frame(panel: .note4, packed: bytes)
    }
}

public struct Scene: Equatable, Codable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case focus, print, note, photo }
    public var kind: Kind
    public var title: String
    public var body: String
    public var tasks: [String]
    public var minutes: Int
    public var edition: Int
    public var photo: Data?
    public var fill: Bool
    public var dither: Bool

    public init(_ kind: Kind, title: String = "", body: String = "", tasks: [String] = [],
                minutes: Int = 25, edition: Int = 0, photo: Data? = nil, fill: Bool = true, dither: Bool = false) {
        self.kind = kind
        self.title = title
        self.body = body
        self.tasks = tasks
        self.minutes = minutes
        self.edition = edition
        self.photo = photo
        self.fill = fill
        self.dither = dither
    }

    public static let focus = Scene(.focus, title: "My priorities", tasks: [
        "Finish what matters most", "Take a screen-free break", "Plan tomorrow’s first step"
    ])
    public static let note = Scene(.note, title: "One idea", body: "What would you do with an uninterrupted hour today?")
    public static func artwork(_ index: Int) -> Scene {
        let n = Almanac.wrap(index)
        let entry = Almanac.entries[n]
        return Scene(.print, title: entry.name, body: entry.line, edition: n)
    }

    /// Opaque sRGB source for a vendor PNG or a Tinta preview. Coordinates start at top left.
    public func pixels(for profile: Profile) throws -> [UInt8] {
        guard title.count <= 100, body.count <= 300, tasks.allSatisfy({ $0.count <= 100 }),
              (1...90).contains(minutes), (0..<Almanac.entries.count).contains(edition)
        else { throw InkError.invalid("This content is too long for the template.") }
        let sheet = try Sheet()
        switch kind {
        case .focus:
            guard profile == .mono, tasks.count == 3 else {
                throw InkError.invalid("Use three priorities and the black-and-white NOTE4 profile.")
            }
            try sheet.focus(self)
        case .print: try sheet.printScene(self, profile)
        case .note: try sheet.note(self, profile)
        case .photo:
            guard let photo else { throw InkError.invalid("Choose a photo to preview it.") }
            try sheet.photo(photo, fill: fill)
        }
        return sheet.bytes()
    }

    /// On a focus page the dial is overlaid on the board so buttons work offline.
    public func base(for profile: Profile) throws -> Frame {
        try Frame(panel: profile.panel, rgba: pixels(for: profile), dither: dither && kind != .focus)
    }

    public func render(for profile: Profile, state: Focus? = nil) throws -> Frame {
        let base = try base(for: profile)
        if kind != .focus { return base }
        return try (state ?? Focus(minutes: minutes)).overlay(base)
    }

    public static func pairing(for profile: Profile) throws -> Frame {
        let sheet = try Sheet()
        sheet.fill(0,0,400,66, .black)
        sheet.lineText("TINTA   /   BLUETOOTH", 25, 42, 21, "HelveticaNeue-Bold", .white)
        sheet.lineText("Enter this code on your device", 25, 226, 20, "HelveticaNeue-Bold")
        sheet.lineText("Press the center button to cancel.", 25, 261, 17)
        return try Frame(panel: profile.panel, rgba: sheet.bytes())
    }
}

enum Ink {
    case black, white, red, yellow, gray(Int)
    var color: CGColor {
        switch self {
        case .black: CGColor(red: 0, green: 0, blue: 0, alpha: 1)
        case .white: CGColor(red: 1, green: 1, blue: 1, alpha: 1)
        case .red: CGColor(red: 1, green: 0, blue: 0, alpha: 1)
        case .yellow: CGColor(red: 1, green: 1, blue: 0, alpha: 1)
        case .gray(let value): CGColor(gray: CGFloat(value) / 255, alpha: 1)
        }
    }
}

final class Sheet {
    let c: CGContext
    init() throws {
        guard let ctx = CGContext(data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 1600,
                                  space: Raster.rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw InkError.invalid("Could not allocate the drawing surface.") }
        c = ctx
        c.translateBy(x: 0, y: 300)
        c.scaleBy(x: 1, y: -1)
        c.setShouldAntialias(false)
        c.setShouldSmoothFonts(false)
        fill(0,0,400,300,.white)
    }
    func bytes() -> [UInt8] {
        c.flush()
        return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: 480000))
    }
    func fill(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ ink: Ink) {
        c.setFillColor(ink.color)
        c.fill(CGRect(x: x,y: y,width: width,height: height))
    }
    func ellipse(_ x: CGFloat,_ y: CGFloat,_ rx: CGFloat,_ ry: CGFloat, _ ink: Ink) {
        c.setFillColor(ink.color)
        c.fillEllipse(in: CGRect(x:x-rx,y:y-ry,width:rx*2,height:ry*2))
    }
    func circle(_ x: CGFloat,_ y: CGFloat,_ r: CGFloat, _ ink: Ink) { ellipse(x,y,r,r,ink) }
    func polygon(_ pts: [(CGFloat,CGFloat)], _ ink: Ink) {
        c.beginPath()
        c.addLines(between: pts.map { CGPoint(x:$0.0,y:$0.1) })
        c.closePath()
        c.setFillColor(ink.color)
        c.fillPath()
    }
    func stroke(_ pts: [(CGFloat,CGFloat)], _ width: CGFloat, _ ink: Ink) {
        c.setLineWidth(width)
        c.setStrokeColor(ink.color)
        c.beginPath()
        c.addLines(between: pts.map { CGPoint(x:$0.0,y:$0.1) })
        c.strokePath()
    }

    func textLine(_ text: String, _ size: CGFloat, _ font: String, _ ink: Ink) -> CTLine {
        let attrs: [NSAttributedString.Key:Any] = [
            .init(kCTFontAttributeName as String): CTFontCreateWithName(font as CFString, size, nil),
            .init(kCTForegroundColorAttributeName as String): ink.color
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attrs))
    }
    func measure(_ text: String,_ size: CGFloat,_ font: String) -> CGFloat {
        CGFloat(CTLineGetTypographicBounds(textLine(text,size,font,.black),nil,nil,nil))
    }
    func lineText(_ text: String,_ x: CGFloat,_ baseline: CGFloat,_ size: CGFloat,
                  _ font: String = "HelveticaNeue",_ ink: Ink = .black) {
        let line = textLine(text,size,font,ink)
        c.saveGState()
        c.translateBy(x:x,y:baseline)
        c.scaleBy(x:1,y:-1)
        c.textMatrix = .identity
        c.textPosition = .zero
        CTLineDraw(line,c)
        c.restoreGState()
    }
    func fitted(_ text: String,_ x: CGFloat,_ baseline: CGFloat,_ maxWidth: CGFloat,
                _ maxSize: Int,_ minSize: Int,_ font: String = "HelveticaNeue-Bold",_ ink: Ink = .black) throws {
        let title = text.replacingOccurrences(of: "\n", with: " ")
        for sz in stride(from: maxSize, through: minSize, by: -1) {
            if measure(title,CGFloat(sz),font) <= maxWidth {
                lineText(title,x,baseline,CGFloat(sz),font,ink)
                return
            }
        }
        throw InkError.invalid("Shorten “\(String(text.prefix(18)))…” to fit the screen.")
    }

    // The two-line captions sit directly below the print. Choose the break by
    // actual type width so a wide first line doesn't leave a one-word ending.
    func balancedPair(_ words: [Substring], width: CGFloat, size: CGFloat, font: String) -> [String]? {
        guard words.count > 1 else { return nil }
        var best: [String]?
        var cost = CGFloat.infinity
        let weakEnds: Set<String> = ["a", "an", "the", "to", "of", "for", "and", "with", "your", "next", "first"]
        for split in 1..<words.count {
            let first = words[..<split].joined(separator: " ")
            let left = measure(first, size, font)
            if left > width { break }
            let second = words[split...].joined(separator: " ")
            let right = measure(second, size, font)
            guard right <= width else { continue }
            let singleWord = split == 1 || split == words.count - 1
            let weak = weakEnds.contains(words[split - 1].lowercased())
            let imbalance = left < right ? (right - left) * 1.3 : left - right
            let score = imbalance + (singleWord ? width : 0) + (weak ? size * 3 : 0)
            if score < cost {
                cost = score
                best = [first, second]
            }
        }
        return best
    }

    func paragraph(_ text: String, in area: CGRect, size: Int, minimum: Int, font: String) throws {
        let chunks = text.split(whereSeparator: { $0.isWhitespace })
        if chunks.isEmpty { return }
        for n in stride(from: size, through: minimum, by: -1) {
            let sz = CGFloat(n)
            var rows: [String] = []
            var line = ""
            for chunk in chunks {
                let test = line.isEmpty ? String(chunk) : line + " " + chunk
                if !line.isEmpty && measure(test,sz,font) > area.width {
                    rows.append(line)
                    line = String(chunk)
                } else { line = test }
            }
            rows.append(line)
            let height = sz + (sz + 4) * CGFloat(rows.count - 1)
            guard height <= area.height, rows.allSatisfy({ measure($0,sz,font) <= area.width }) else { continue }
            if rows.count == 2, let pair = balancedPair(chunks, width: area.width, size: sz, font: font) {
                rows = pair
            }
            let start = area.midY - height/2 + sz * 0.8
            for (idx, row) in rows.enumerated() {
                lineText(row,area.minX,(start + CGFloat(idx) * (sz + 4)).rounded(),sz,font)
            }
            return
        }
        throw InkError.invalid("This text won’t fit. Try a shorter sentence.")
    }
    func focus(_ scene: Scene) throws {
        try fitted(scene.title,20,33,354,26,18)
        fill(18,43,364,2,.black)
        lineText("min",140,115,18,"HelveticaNeue-Bold")
        lineText("BLOCKS",215,74,17,"HelveticaNeue-Bold")
        fill(18,130,364,2,.black)
        for (i,task) in scene.tasks.enumerated() {
            try fitted(task,56,164+CGFloat(i)*43,315,20,14,"HelveticaNeue-Medium")
        }
        fill(18,266,364,2,.black)
        lineText("Press  ·  start / pause",20,288,14,"HelveticaNeue-Medium")
        lineText("Hold  ·  mark done",246,288,14,"HelveticaNeue-Medium")
    }
    func note(_ scene: Scene, _ profile: Profile) throws {
        let accent: Ink = profile == .color ? .red : .black
        fill(0,0,400,64,profile == .color ? .yellow : .black)
        try fitted(scene.title,20,43,311,31,16,"HelveticaNeue-Bold",profile == .color ? .black : .white)
        circle(360,32,15,profile == .color ? .red : .white)
        try paragraph(scene.body,in:CGRect(x:20,y:75,width:355,height:185),size:40,minimum:18,font:"Georgia-Bold")
        fill(20,273,356,5,accent)
    }
    func photo(_ data: Data, fill: Bool) throws {
        let opts: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true, kCGImageSourceThumbnailMaxPixelSize:1600]
        guard data.count <= 30_000_000, let src = CGImageSourceCreateWithData(data as CFData,nil),
              let thumb = CGImageSourceCreateThumbnailAtIndex(src,0,opts as CFDictionary) else {
            throw InkError.invalid("Choose a valid photo under 30 MB.")
        }
        let sx = 400 / CGFloat(thumb.width), sy = 300 / CGFloat(thumb.height)
        let scale = fill ? max(sx,sy) : min(sx,sy)
        let w = CGFloat(thumb.width) * scale, h = CGFloat(thumb.height) * scale
        c.saveGState()
        c.interpolationQuality = .high
        c.translateBy(x:0,y:300)
        c.scaleBy(x:1,y:-1)
        c.draw(thumb,in:CGRect(x:(400-w)/2,y:(300-h)/2,width:w,height:h))
        c.restoreGState()
    }
}
