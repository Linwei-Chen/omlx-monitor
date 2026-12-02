// 生成 Finder 图标；图案为深蓝底上的两条吞吐曲线。
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

func iconPNG(_ size: Int) -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                        bytesPerRow: size * 4, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(size) / 256, y: CGFloat(size) / 256)
    let tile = CGPath(roundedRect: CGRect(x: 14, y: 14, width: 228, height: 228),
                      cornerWidth: 51, cornerHeight: 51, transform: nil)
    ctx.addPath(tile)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: space,
                              colors: [CGColor(srgbRed: 0.10, green: 0.20, blue: 0.33, alpha: 1),
                                       CGColor(srgbRed: 0.035, green: 0.075, blue: 0.16, alpha: 1)] as CFArray,
                              locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 40, y: 220), end: CGPoint(x: 204, y: 30), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    func trace(_ points: [CGPoint], _ color: CGColor) {
        ctx.setStrokeColor(color)
        ctx.setLineWidth(13)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        ctx.addLines(between: points)
        ctx.strokePath()
    }
    trace([.init(x: 45,y: 144), .init(x: 78,y: 144), .init(x: 102,y: 183), .init(x: 132,y: 125), .init(x: 158,y: 159), .init(x: 210,y: 159)],
          CGColor(srgbRed: 0.32, green: 0.91, blue: 0.80, alpha: 1))
    trace([.init(x: 45,y: 83), .init(x: 98,y: 83), .init(x: 121,y: 103), .init(x: 147,y: 74), .init(x: 170,y: 93), .init(x: 210,y: 93)],
          CGColor(srgbRed: 0.43, green: 0.71, blue: 1, alpha: 1))
    let out = NSMutableData()
    let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest))
    return out as Data
}

func packed(_ type: String, _ data: Data) -> Data {
    var length = UInt32(data.count + 8).bigEndian
    return Data(type.utf8) + withUnsafeBytes(of: &length) { Data($0) } + data
}

let groups = [("icp4",16), ("icp5",32), ("icp6",64), ("ic07",128), ("ic08",256), ("ic09",512),
              ("ic10",1024), ("ic11",32), ("ic12",64), ("ic13",256), ("ic14",512)]
var body = Data()
for (type, size) in groups { body.append(packed(type, iconPNG(size))) }
try packed("icns", body).write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
