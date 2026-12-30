// Draws the app icon: the mark on the night of the track. Run from the repository root: swift Scripts/make-icon.swift
import AppKit

let folder = URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset")

func draw(pixels: Int, rounded: Bool, to name: String) {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: (rounded ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue)!
    let size = CGFloat(pixels)
    func color(_ hex: Int) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    // Mac icons carry their own margin and corners; iOS masks a full square.
    let box = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: rounded ? size * 0.098 : 0, dy: rounded ? size * 0.098 : 0)
    if rounded {
        context.addPath(CGPath(roundedRect: box, cornerWidth: box.width * 0.225, cornerHeight: box.width * 0.225, transform: nil))
        context.clip()
    }
    let night = CGGradient(
        colorsSpace: nil, colors: [color(0x2A2C32), color(0x141518)] as CFArray, locations: nil)!
    context.drawLinearGradient(
        night, start: CGPoint(x: box.minX, y: box.maxY), end: CGPoint(x: box.maxX, y: box.minY), options: [])
    // The same shape as KMark in App/Design/Brand.swift, on a grid of 34 by 30 that grows downwards.
    let polygons: [[(CGFloat, CGFloat)]] = [
        [(9, 2), (16, 2), (7, 28), (0, 28)],
        [(19, 2), (26, 2), (17, 14), (23, 28), (15, 28), (10, 15)],
        [(29, 2), (34, 2), (24, 15), (29, 28), (25, 28), (19, 14)],
    ]
    let unit = box.width * 0.6 / 34
    context.setFillColor(color(0xFF581F))
    for polygon in polygons {
        context.addLines(between: polygon.map { CGPoint(x: box.midX + ($0.0 - 17) * unit, y: box.midY - ($0.1 - 15) * unit) })
        context.closePath()
        context.fillPath()
    }
    let image = NSBitmapImageRep(cgImage: context.makeImage()!)
    try! image.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
}

draw(pixels: 1024, rounded: false, to: "ios-1024.png")
draw(pixels: 1024, rounded: false, to: "../../../Watch/Assets.xcassets/AppIcon.appiconset/watch-1024.png")
var images = [#"{"filename":"ios-1024.png","idiom":"universal","platform":"ios","size":"1024x1024"}"#]
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "mac-\(points)@\(scale)x.png"
        draw(pixels: points * scale, rounded: true, to: name)
        images.append(#"{"filename":"\#(name)","idiom":"mac","scale":"\#(scale)x","size":"\#(points)x\#(points)"}"#)
    }
}
let contents = #"{"images":[\#(images.joined(separator: ","))],"info":{"author":"xcode","version":1}}"#
try! Data(contents.utf8).write(to: folder.appending(path: "Contents.json"))
