#!/usr/bin/env swift
// Draw an original four-ink mountain stamp. Run from the Tinta checkout.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: "Studio/Resources/Assets.xcassets", isDirectory: true)
let icons = root.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
let info: [String: Any] = ["author":"xcode","version":1]
var images: [[String:String]] = []
func describe(_ url: URL, _ manifest: [String:Any]) throws {
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
    try (data + Data("\n".utf8)).write(to: url.appendingPathComponent("Contents.json"), options: .atomic)
}

func draw(side: Int, scale: Int, mac: Bool) throws {
    let n = side * scale
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let alpha = mac ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast
    let raster = max(n, 1024)
    let ctx = CGContext(data:nil, width:raster, height:raster, bitsPerComponent:8, bytesPerRow:raster*4,
                        space:space, bitmapInfo:alpha.rawValue)!
    let k = CGFloat(raster) / 1024
    ctx.translateBy(x:0, y:CGFloat(raster))
    ctx.scaleBy(x:k,y:-k)
    func color(_ value:Int) -> CGColor {
        let c = [16,8,0].map { CGFloat(value >> $0 & 255)/255 }
        return CGColor(colorSpace:space,components:c+[1])!
    }
    let paper = color(0xfff9e9), yellow = color(0xffce18), ink = color(0x191a1b), vermilion = color(0xf53718)
    func polygon(_ fill:CGColor,_ points:[(Int,Int)]) {
        ctx.beginPath()
        for (i,p) in points.enumerated() {
            if i==0 { ctx.move(to:CGPoint(x:p.0,y:p.1)) }
            else { ctx.addLine(to:CGPoint(x:p.0,y:p.1)) }
        }
        ctx.closePath()
        ctx.setFillColor(fill)
        ctx.fillPath()
    }
    func box(_ rect:CGRect, _ radius:CGFloat) -> CGPath {
        CGPath(roundedRect:rect,cornerWidth:radius,cornerHeight:radius,transform:nil)
    }
    let entire = CGRect(x:0,y:0,width:1024,height:1024)
    if mac {
        let plate = box(entire.insetBy(dx:100, dy:100),185)
        ctx.saveGState()
        ctx.setShadow(offset:CGSize(width:0,height:-13), blur:23, color:CGColor(gray:0,alpha:0.24))
        ctx.addPath(plate)
        ctx.setFillColor(paper)
        ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(plate)
        ctx.clip()
        ctx.translateBy(x:100,y:100)
        ctx.scaleBy(x:824/1024,y:824/1024)
    }
    ctx.setFillColor(paper)
    ctx.fill(entire)
    ctx.addPath(box(entire.insetBy(dx:86,dy:86),149))
    ctx.clip()
    ctx.setFillColor(yellow)
    ctx.fill(entire)
    ctx.setFillColor(vermilion)
    ctx.fillEllipse(in:CGRect(x:480,y:180,width:363,height:363))
    polygon(paper,[(0,664),(155,512),(206,548),(418,300),(582,488),(646,439),
                   (862,641),(1024,497),(1024,1024),(0,1024)])
    polygon(ink,[(0,756),(155,583),(213,617),(336,489),(304,582),(430,446),(401,552),
                 (514,483),(594,568),(647,514),(849,719),(1024,563),(1024,1024),(0,1024)])
    polygon(vermilion,[(0,809),(226,752),(376,665),(434,688),(607,592),(694,690),
                       (549,743),(348,883),(0,1024)])
    if n >= 48 {
        polygon(ink,[(157,327),(221,338),(276,307),(230,372)])
        polygon(ink,[(260,243),(305,249),(352,218),(315,277)])
    }
    let target = CGContext(data:nil, width:n, height:n, bitsPerComponent:8, bytesPerRow:n*4,
                           space:space, bitmapInfo:alpha.rawValue)!
    target.interpolationQuality = .high
    target.draw(ctx.makeImage()!,in:CGRect(x:0,y:0,width:n,height:n))
    let filename = mac ? "Mac-\(side)@\(scale)x.png" : "iOS-1024.png"
    let url = icons.appendingPathComponent(filename)
    let destination = CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(destination,target.makeImage()!,nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    var entry = ["size":"\(side)x\(side)","filename":filename,"idiom":mac ? "mac" : "universal"]
    if mac { entry["scale"] = "\(scale)x" } else { entry["platform"] = "ios" }
    images.append(entry)
}

try describe(root, ["info":info])
try FileManager.default.createDirectory(at: icons, withIntermediateDirectories:true)
try draw(side:1024,scale:1,mac:false)
for side in [16,32,128,256,512] {
    for scale in 1...2 { try draw(side:side,scale:scale,mac:true) }
}
try describe(icons, ["images":images,"info":info])
