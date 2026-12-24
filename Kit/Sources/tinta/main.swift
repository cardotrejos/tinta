import Foundation
import TintaKit
import TintaZectrix

let help = """
tinta usb status | verify [note4|note4c]        Read status or test in memory
tinta usb note4|note4c clock                    Sync the local clock
tinta usb note4|note4c read PATH.png            Read the displayed pixels
tinta usb note4|note4c key KEY                  UP, DOWN, OK, HOLD, RESET, HOME, SECONDARY or PAIR
tinta usb send SCENE.json PROFILE [--pin]       Send over USB and verify the readback
tinta assets DIRECTORY                          Generate prints, examples and ESP-IDF data
tinta render SCENE.json PROFILE PATH            Write PATH.png and PATH.bin
tinta stock SCENE.json PROFILE IP               Compatible factory firmware only
Profiles: note4 | gray16 | note4c
"""
func write(_ bytes: Data, _ name: String) throws {
    try bytes.write(to: URL(fileURLWithPath: name),options:.atomic)
}
func assets(_ folder: String) throws {
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    let root = folder + "/"
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    for (key,scene) in [("focus",Scene.focus),("note",.note),("print",.artwork(0))] {
        try write(encoder.encode(scene),root+key+".json")
    }
    try write(Data(Scene.focus.base(for:.mono).bytes),root+"focus.bin")
    try write(Scene.focus.render(for:.mono).png(),root+"focus.png")
    try write(Scene.note.render(for:.color).png(),root+"note.png")
    for p in [Profile.mono, .color] {
        let pair = try Scene.pairing(for:p)
        let prefix = root + "pair-\(p.rawValue)"
        try write(pair.png(),prefix+".png")
        try write(Data(pair.bytes),prefix+".bin")
    }
    var gallery = Data()
    for index in Almanac.entries.indices {
        let frame = try Scene.artwork(index).render(for:.color)
        gallery.append(contentsOf:frame.bytes)
        try write(frame.png(), root+String(format:"plate-%02d.png",index+1))
    }
    try write(gallery,root+"gallery.bin")
    print("\(Almanac.entries.count) prints, \(gallery.count) bytes. Focus and pairing templates ready.")
}

func load(_ path: String, _ name: String) throws -> (Scene,Profile) {
    guard let profile = Profile(rawValue:name) else { throw InkError.invalid(help) }
    let scene = try JSONDecoder().decode(Scene.self,from:Data(contentsOf:URL(fileURLWithPath:path)))
    return (scene,profile)
}
func main() async throws {
    let args = Array(CommandLine.arguments.dropFirst())
    switch (args.first,args.count) {
    #if os(macOS)
    case ("usb",_): try await runUSB(Array(args.dropFirst()))
    #endif
    case ("assets",2): try assets(args[1])
    case ("render",4):
        let (scene,profile) = try load(args[1],args[2])
        let frame = try scene.render(for:profile)
        try write(frame.png(),args[3]+".png")
        try write(Data(frame.bytes),args[3]+".bin")
        print("\(profile.title), \(frame.bytes.count) bytes")
    case ("stock",4):
        let (scene,profile) = try load(args[1],args[2])
        if profile == .color {
            print(try await Stock.sendNote4C(scene.render(for:profile),ip:args[3]))
        } else {
            let png = try scene.kind == .focus ? scene.render(for:profile).png() :
                Raster.png(Raster.image(rgba:scene.pixels(for:profile)))
            print(try await Stock.sendNote4(png:png,gray:profile == .gray,ip:args[3]))
        }
    default: print(help)
    }
}

do { try await main() } catch {
    FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
    exit(1)
}
