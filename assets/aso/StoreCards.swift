// swift assets/aso/StoreCards.swift
// Add --web to render compact images for the four product pages.
// Use the unchanged simulator captures as the source. Render opaque App Store PNGs.
import AppKit
import ImageIO

struct Page {
    let image: String
    let headline: [String]
    let accent: [String]
    let caption: [String]
}

let web = CommandLine.arguments.contains("--web")
let locales = ["en-US", "zh-Hans", "zh-Hant", "ja"]
let demo = ["DEMO", "模拟演示", "模擬示範", "デモ画面"]
let pages = [
    Page(image: "01-level",
         headline: ["How loud is", "房间里", "房間裡", "部屋の音は"],
         accent: ["your room?", "有多响？", "有多響？", "何デシベル？"],
         caption: ["See estimated dB(A) and the peak frequency.", "看环境分贝估值，记下最突出的频率。", "查看環境分貝估值和最突出的頻率。", "騒音レベルの目安と主な周波数を表示。"]),
    Page(image: "02-composition",
         headline: ["Track down", "夜里那声嗡，", "夜裡的嗡嗡聲", "夜のうなり音、"],
         accent: ["that hum", "从哪儿来？", "從哪裡來？", "どこから？"],
         caption: ["Switch off the fan. Watch the spectrum.", "关掉风扇，看看哪根尖峰消失了。", "關掉電扇，看看哪個尖峰消失了。", "扇風機を止めて、ピークの変化を確認。"]),
    Page(image: "05-hotspots",
         headline: ["Build your own", "把测过的地方", "把量過的地方", "自分だけの"],
         accent: ["noise map", "标在地图上", "標在地圖上", "騒音マップ"],
         caption: ["Compare your own readings by area.", "按需关联地点，对比各处的平均声级。", "可選擇記錄地點，比較各區的平均音量。", "位置情報をオンにして、場所ごとに比較。"]),
    Page(image: "04-history",
         headline: ["What changed", "再测一次，", "再量一次，", "前回と比べて"],
         accent: ["since last time?", "哪里变了？", "哪裡變了？", "何が変わった？"],
         caption: ["Compare levels and frequency bands over time.", "翻看历史声级和低、中、高频占比。", "查看歷次音量和低、中、高頻的占比。", "履歴で音の大きさと帯域ごとの割合を確認。"]),
    Page(image: "03-experiment",
         headline: ["Explore waves", "两列声波", "兩道聲波", "音を出さずに"],
         accent: ["in silence", "能相互抵消吗？", "能互相抵銷嗎？", "波の干渉を体験"],
         caption: ["Simulated 180 Hz tone. Real results vary.", "180 Hz 无声模拟。实测效果因位置而异。", "180 Hz 無聲模擬。實測結果因位置而異。", "180 Hz の無音デモ。実測値は場所で変わります。"])
]

func color(_ rgb: Int, _ opacity: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
            green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: opacity)
}

func rounded(_ rect: NSRect, _ radius: CGFloat, _ fill: NSColor) {
    fill.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}

func typeLine(_ text: String, _ origin: NSPoint, _ width: CGFloat, _ size: CGFloat,
              _ weight: NSFont.Weight, _ tint: NSColor, _ centered: Bool = true) {
    var point = size
    while point >= 28 {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: point, weight: weight),
            .foregroundColor: tint, .kern: point * -0.018
        ]
        let w = (text as NSString).size(withAttributes: attrs).width
        if w <= width {
            let x = centered ? origin.x + (width-w)/2 : origin.x
            (text as NSString).draw(at: NSPoint(x:x, y:origin.y), withAttributes: attrs)
            return
        }
        point -= 1
    }
    fatalError("Text exceeds safe width")
}

func render(_ locale: Int, _ pageNumber: Int, _ size: String, _ width: Int, _ height: Int) throws {
    let page = pages[pageNumber], language = locales[locale]
    let input = "fastlane/screenshots/\(language)/\(size)-\(page.image).png"
    let image = NSImage(contentsOfFile: input)!
    guard let rep = image.representations.first, rep.pixelsWide == (web ? 1320 : width), rep.pixelsHigh == (web ? 2868 : height) else {
        fatalError("Capture size mismatch for \(input)")
    }
    let cg = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    let scale = CGFloat(width) / 1320
    let h = CGFloat(height) / scale
    cg.translateBy(x:0, y:CGFloat(height))
    cg.scaleBy(x:scale, y:-scale)
    NSGraphicsContext.current = NSGraphicsContext(cgContext:cg, flipped:true)
    NSGraphicsContext.current?.imageInterpolation = .high
    let ink = color(0xf4f8f3), green = color(0xc2fb57)
    let highlight = [0xc2fb57,0xc2fb57,0x63e1d8,0x63e1d8,0xc2fb57][pageNumber]
    NSGradient(starting:color(0x101914), ending:color(0x091011))!.draw(in:NSRect(x:0,y:0,width:1320,height:h),angle:80)
    NSGradient(starting:color(highlight,0.24),ending:color(highlight,0))!.draw(
        fromCenter:NSPoint(x:900,y:1470),radius:0,toCenter:NSPoint(x:900,y:1470),radius:1390,options:[])
    for (j,v) in [23,48,74,36,54,21].enumerated() {
        rounded(NSRect(x:86+CGFloat(j*14),y:102-CGFloat(v)/2,width:9,height:CGFloat(v)),4.5,green)
    }
    typeLine("NoiseLab", NSPoint(x:188,y:66),480,58,.bold,ink,false)
    typeLine(demo[locale]+"   /   0\(pageNumber+1)", NSPoint(x:891,y:78),390,39,.semibold,color(0xbdcbc6))
    rounded(NSRect(x:84,y:176,width:1152,height:2),1,color(0x51635d,0.55))
    typeLine(page.headline[locale],NSPoint(x:48,y:209),1224,145,.bold,ink)
    typeLine(page.accent[locale],NSPoint(x:48,y:380),1224,146,.bold,color(highlight))
    typeLine(page.caption[locale],NSPoint(x:65,y:594),1190,49,.medium,color(0xdef0e6))
    let w: CGFloat = 950
    let bounds = NSRect(x:(1320-w)/2,y:719,width:w,height:w*CGFloat(height)/CGFloat(width))
    rounded(bounds.insetBy(dx:-10,dy:-10),121,color(0x697973))
    rounded(bounds.insetBy(dx:-7,dy:-7),118,color(0x0a100e))
    NSBezierPath(roundedRect:bounds,xRadius:111,yRadius:111).addClip()
    image.draw(in:bounds,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
    NSGraphicsContext.restoreGraphicsState()
    let folder = web ? "docs/launch/\(language)/" : ".build/aso/screenshots/\(language)/"
    let dir = URL(fileURLWithPath:folder)
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
    let stem = page.image.dropFirst(3)
    let file = dir.appendingPathComponent(web ? "\(stem).jpg" : "\(size)-0\(pageNumber+1)-\(stem).png")
    let output = CGImageDestinationCreateWithURL(file as CFURL, (web ? "public.jpeg" : "public.png") as CFString, 1, nil)!
    let options = [kCGImageDestinationLossyCompressionQuality: 0.86] as CFDictionary
    CGImageDestinationAddImage(output, cg.makeImage()!, web ? options : nil)
    precondition(CGImageDestinationFinalize(output))

}

for language in locales.indices {
    for n in pages.indices where !web || n < 3 {
        for (size,width,height) in (web ? [("large",528,1147)] : [("large",1320,2868),("medium",1206,2622)]) {
            try autoreleasepool { try render(language,n,size,width,height) }
        }
    }
    print("Rendered \(locales[language])")
}
