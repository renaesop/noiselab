import CoreGraphics
import Foundation
import ImageIO

// A running process can still be showing the white launch screen. All five
// NoiseLab pages have a dark canvas and a large lime or orange action button.
func showsNoiseLab(_ image: CGImage) -> Bool {
    let width = 80, height = 160
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
          let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    var dark = 0, accent = 0
    for offset in stride(from: 0, to: width * height * 4, by: 4) {
        let r = data[offset], g = data[offset + 1], b = data[offset + 2]
        if max(r, g, b) < 72 { dark += 1 }
        if r > 155 && g > 115 && b < 140 && max(r, g) > 215 { accent += 1 }
    }
    return dark > width * height / 3 && accent > width * height / 100
}

if CommandLine.arguments.count == 3 && CommandLine.arguments[1] == "--check" {
    let file = URL(fileURLWithPath: CommandLine.arguments[2])
    guard let src = CGImageSourceCreateWithURL(file as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil), showsNoiseLab(image) else { exit(1) }
    exit(0)
}

// Preserve the simulator pixels and dimensions. Encode as RGB for App Store Connect.
guard CommandLine.arguments.count == 2 else { fatalError("Pass the simulator screenshot directory") }
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let locales = ["zh-Hans", "zh-Hant", "en", "ja"]
guard locales.contains(root.lastPathComponent) else { fatalError("Unrecognized screenshot language directory") }
let language = root.lastPathComponent == "en" ? "en-US" : root.lastPathComponent
let output = URL(fileURLWithPath: "fastlane/screenshots/" + language)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let pages = ["level", "composition", "experiment", "history", "hotspots"]
for (index, page) in pages.enumerated() {
    let file = root.appendingPathComponent(page + ".png")
    guard let src = CGImageSourceCreateWithURL(file as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil),
          showsNoiseLab(image),
          [1320: 2868, 1290: 2796, 1206: 2622, 1179: 2556][image.width] == image.height,
          let context = CGContext(data: nil, width: image.width, height: image.height,
                                  bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
        fputs("Expected a rendered NoiseLab screen at " + file.path + "\n", stderr)
        exit(1)
    }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let size = image.width >= 1290 ? "large" : "medium"
    let url = output.appendingPathComponent("\(size)-0\(index+1)-\(page).png")
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(destination))
}
