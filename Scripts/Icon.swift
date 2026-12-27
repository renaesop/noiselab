import Foundation
import CoreGraphics
import ImageIO

// Repeat the six bars in the in-app wordmark. Leave corner masking to iOS.
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 4096,
                        space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let field = [CGColor(red: 0.12, green: 0.17, blue: 0.12, alpha: 1),
             CGColor(red: 0.025, green: 0.04, blue: 0.045, alpha: 1)]
let gradient = CGGradient(colorsSpace: space, colors: field as CFArray, locations: nil)!
context.drawLinearGradient(gradient, start: CGPoint(x: 90, y: 1024), end: CGPoint(x: 650, y: 0),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
context.setFillColor(red: 0.76, green: 0.985, blue: 0.34, alpha: 1)
for (i, h) in [185, 410, 656, 320, 488, 214].enumerated() {
    let rect = CGRect(x: 160 + i * 122, y: (1024-h)/2, width: 94, height: h)
    context.addPath(CGPath(roundedRect: rect, cornerWidth: 47, cornerHeight: 47, transform: nil))
    context.fillPath()
}
let url = URL(fileURLWithPath: "NoiseLab/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
precondition(CGImageDestinationFinalize(destination))
