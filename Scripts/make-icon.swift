// Draws the app icon: three lanes that are also bars. Run from the repository root: swift Scripts/make-icon.swift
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
    context.setFillColor(color(0x14171C))
    context.fill(box)
    let lane = box.width * 0.13
    let left = box.minX + box.width * 0.2
    for (index, (hex, share)) in [(0x00A888, 0.32), (0x338CED, 0.60), (0xE76624, 0.45)].enumerated() {
        let y = box.midY + (CGFloat(index) - 1) * lane * 1.62 - lane / 2
        for (fill, width) in [(0x262B33, 0.60), (hex, share)] {
            let bar = CGRect(x: left, y: y, width: box.width * width, height: lane)
            context.setFillColor(color(fill))
            context.addPath(CGPath(roundedRect: bar, cornerWidth: lane / 2, cornerHeight: lane / 2, transform: nil))
            context.fillPath()
        }
    }
    let image = NSBitmapImageRep(cgImage: context.makeImage()!)
    try! image.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
}

draw(pixels: 1024, rounded: false, to: "ios-1024.png")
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
