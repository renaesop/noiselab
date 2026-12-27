import CoreGraphics
import Foundation
import ImageIO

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
          [1320: 2868, 1290: 2796, 1206: 2622, 1179: 2556][image.width] == image.height,
          let context = CGContext(data: nil, width: image.width, height: image.height,
                                  bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
        fatalError("Expected an iPhone capture at " + file.path)
    }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let size = image.width >= 1290 ? "large" : "medium"
    let url = output.appendingPathComponent("\(size)-0\(index+1)-\(page).png")
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(destination))
}
