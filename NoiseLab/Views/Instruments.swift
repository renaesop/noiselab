import SwiftUI

enum Ink {
    static let background = Color(red: 0.044, green: 0.054, blue: 0.056)
    static let panel = Color(red: 0.094, green: 0.11, blue: 0.115)
    static let rule = Color.white.opacity(0.095)
    static let faint = Color(red: 0.59, green: 0.63, blue: 0.64)
    static let lime = Color(red: 0.76, green: 0.985, blue: 0.34)
    static let cyan = Color(red: 0.34, green: 0.82, blue: 0.84)
    static let lilac = Color(red: 0.73, green: 0.64, blue: 1)
    static let orange = Color(red: 1, green: 0.60, blue: 0.39)
    static let bands = [lime, cyan, lilac]
}

func decimal(_ value: Double) -> String { String(format: "%.1f", value) }
func frequencyLabel(_ hz: Double) -> String {
    if hz < 1 { return "—" }
    return hz < 1000 ? String(format: "%.0f", hz) : String(format: "%.2fk", hz / 1000)
}

/// Commit each choice with a direct button action, even while the meter redraws.
struct MeasurementChoice: View {
    let title: String
    let first: String
    let second: String
    @Binding var selection: Bool

    var body: some View {
        HStack(spacing: 0) {
            choice(first, value: false)
            choice(second, value: true)
        }
        .padding(.horizontal, 3)
        .floatingGlass(in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func choice(_ label: String, value: Bool) -> some View {
        Button { selection = value } label: {
            Text(label).font(.subheadline.weight(.semibold))
                .foregroundStyle(selection == value ? Ink.lime : .white)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(selection == value ? Ink.lime.opacity(0.13) : .clear, in: Capsule())
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection == value ? .isSelected : [])
    }
}

struct Wordmark: View {
    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2.3) {
                ForEach(Array([8, 18, 26, 12, 21, 9].enumerated()), id: \.offset) { _, h in
                    Capsule().fill(Ink.lime).frame(width: 3.2, height: CGFloat(h))
                }
            }
            Text("NoiseLab").font(.system(size: 24, weight: .bold, design: .rounded)).tracking(-0.9)
        }
    }
}

struct LevelDial: View {
    let level: Double
    let scale: LevelScale
    let unit: String
    let weighted: Bool
    let hasInput: Bool
    let clipped: Bool
    let demo: Bool
    let rise: LevelRise?

    private var title: String {
        if clipped { return L("输入削波") }
        if demo { return L("模拟电平") }
        if scale == .digital { return L("实时电平") }
        return scale == .estimated ? L("环境声级 · 粗估") : L("当前声级")
    }

    private var hint: String {
        if clipped { return "" }
        if let rise { return String(format: L("刚才升高 %@ dB"), decimal(rise.increaseDB)) }
        if scale == .digital { return L("越接近 0，声音越响") }
        if demo { return L("模拟信号 · 麦克风关闭") }
        return weighted ? scale.description(for: level) : ""
    }

    private var range: ClosedRange<Double> {
        scale == .digital ? -120...0 : 0...120
    }

    private func position(_ value: Double) -> Double {
        max(0, min(1, (value - range.lowerBound) / (range.upperBound - range.lowerBound)))
    }

    var body: some View {
        GeometryReader { bounds in
            let size = min(bounds.size.width, bounds.size.height / 0.775)
            let fraction = position(level)
            ZStack(alignment: .top) {
                Circle()
                    .fill(RadialGradient(colors: [Ink.lime.opacity(0.075), .clear],
                                         center: .center, startRadius: 0, endRadius: size * 0.5))
                    .frame(width: size, height: size).offset(y: -size * 0.016)
                Canvas { context, canvas in
                    let radius = size * 0.475
                    let center = CGPoint(x: canvas.width / 2, y: size * 0.49)
                    func point(_ fraction: Double, _ r: Double) -> CGPoint {
                        let angle = (.pi / 180.0) * (148 + 244 * fraction)
                        return CGPoint(x: center.x + r * cos(angle), y: center.y + r * sin(angle))
                    }
                    for i in 0...120 {
                        let value = Double(i) / 120
                        let major = i.isMultiple(of: 10)
                        let color = (value <= fraction && hasInput) ? (clipped ? Ink.orange : Ink.lime) :
                            Color.white.opacity(major ? 0.36 : 0.15)
                        var tick = Path()
                        tick.move(to: point(value, radius))
                        tick.addLine(to: point(value, radius - (major ? 21 : 12)))
                        context.stroke(tick, with: .color(color), style: StrokeStyle(lineWidth: major ? 2.6 : 2, lineCap: .round))
                        if i.isMultiple(of: 20) {
                            let db = Int((range.lowerBound + value * (range.upperBound - range.lowerBound)).rounded())
                            let label = Text(String(db)).font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(Ink.faint)
                            context.draw(label, at: point(value, radius - 37))
                        }
                    }
                    if hasInput {
                        if let rise {
                            let held = position(scale.value(rise.peakDBFS))
                            var marker = Path()
                            marker.move(to: point(held, radius + 3))
                            marker.addLine(to: point(held, radius - 18))
                            context.stroke(marker, with: .color(Ink.cyan),
                                           style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        }
                        let p = point(fraction, radius - 6)
                        let dot = Path(ellipseIn: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
                        context.fill(dot, with: .color(.white))
                        context.stroke(dot, with: .color(Ink.background), lineWidth: 2)
                    }
                }
                VStack(spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(clipped ? Ink.orange : Ink.faint)
                    Text(hasInput ? scale.formatted(level) : "—")
                        .font(.system(size: size * 0.205, weight: .medium, design: .rounded))
                        .monospacedDigit().tracking(-2.5).lineLimit(1).minimumScaleFactor(0.65)
                        .frame(width: size * 0.64)
                    Text(unit).font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Ink.lime)
                    if hasInput && !hint.isEmpty {
                        HStack(spacing: 4) {
                            if rise != nil { Image(systemName: "arrow.up.right") }
                            Text(hint)
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(rise == nil ? Ink.faint : Ink.cyan)
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .frame(width: size * 0.68)
                        .padding(.top, 3)
                    }
                }
                .offset(y: size * 0.30)
            }
            .frame(width: bounds.size.width, height: bounds.size.height, alignment: .top)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hasInput ? title + " \(scale.formatted(level)) \(unit) " + hint : L("等待信号"))
    }
}

struct TraceView: View {
    let bars: [Double]
    var inspect = false
    @State private var selection: Int?
    private var peak: Int { bars.indices.max { bars[$0] < bars[$1] } ?? 0 }
    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { proxy in
                let width = proxy.size.width
                let height = proxy.size.height
                let floor = -100.0
                let ceiling = max(-25, ceil((bars[peak] + 8) / 10) * 10)
                let stride = width / Double(bars.count)
                Canvas { context, size in
                    for index in 0...3 {
                        let y = height * Double(index) / 3
                        var path = Path()
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(path, with: .color(Ink.rule), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    }
                    for (index, db) in bars.enumerated() {
                        let relative = min(1, max(0, (db - floor) / (ceiling - floor)))
                        let h = max(2, relative * height)
                        let rect = CGRect(x: Double(index) * stride, y: height - h, width: max(1, stride * 0.65), height: h)
                        let fill = selection == index ? Color.white : (index == peak ? Ink.lime : Ink.lime.opacity(0.80))
                        let paint = GraphicsContext.Shading.linearGradient(
                            Gradient(colors: [fill, fill.opacity(0.35)]),
                            startPoint: CGPoint(x: 0, y: height - h), endPoint: CGPoint(x: 0, y: height))
                        context.fill(Path(roundedRect: rect, cornerRadius: 1.25), with: paint)
                    }
                    if let selection {
                        let x = (Double(selection) + 0.5) * stride
                        var marker = Path()
                        marker.move(to: CGPoint(x: x, y: 0))
                        marker.addLine(to: CGPoint(x: x, y: height))
                        context.stroke(marker, with: .color(.white.opacity(0.8)), lineWidth: 1)
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                    selection = min(bars.count - 1, max(0, Int(value.location.x / max(stride, 0.01))))
                }.onEnded { _ in selection = nil }, including: inspect ? .all : .none)
            }
            HStack {
                Text("20 Hz")
                Spacer()
                Text("200")
                Spacer()
                Text("2k")
                Spacer()
                Text("20 kHz")
            }.font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(Ink.faint)
            if inspect {
                let index = selection ?? peak
                let start = Spectrum.frequency(at: Double(index) / Double(bars.count))
                let end = Spectrum.frequency(at: Double(index + 1) / Double(bars.count))
                HStack {
                    Text(selection == nil ? L("最强频带") : L("选中频带"))
                    Text("\(frequencyLabel(start))–\(frequencyLabel(end)) Hz").monospacedDigit()
                    Spacer()
                    Text(bars[index] <= -120 ? "—" : "\(decimal(bars[index])) dBFS").monospacedDigit()
                }.font(.caption).foregroundStyle(Ink.faint)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct HistoryView: View {
    let values: [Double]
    var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            let bottom = (values.min() ?? 0) - 2
            let top = max(bottom + 5, (values.max() ?? 0) + 2)
            var path = Path()
            for (i, value) in values.enumerated() {
                let x = size.width * CGFloat(i) / CGFloat(values.count - 1)
                let y = size.height * (1 - (value - bottom) / (top - bottom))
                if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            context.stroke(path, with: .color(Ink.cyan), lineWidth: 1.8)
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.addLine(to: CGPoint(x: 0, y: size.height))
            path.closeSubpath()
            context.fill(path, with: .linearGradient(
                Gradient(colors: [Ink.cyan.opacity(0.3), Ink.cyan.opacity(0.01)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        }.frame(height: 64)
    }
}

struct Readout: View {
    let title: String
    let value: String
    var tint = Color.white
    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Ink.faint)
            Text(value).font(.system(size: 22, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.65).foregroundStyle(tint)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}

extension View {
    func panel() -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return padding(18)
            .background(Ink.panel.opacity(0.86), in: shape)
            .overlay(shape.stroke(.linearGradient(colors: [.white.opacity(0.11), .clear, .white.opacity(0.06)],
                                                startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
    }
    func callToAction(color: Color = Ink.lime) -> some View {
        font(.system(size: 17, weight: .semibold)).foregroundStyle(Ink.background)
            .frame(maxWidth: .infinity).frame(height: 54)
            .floatingGlass(in: Capsule(), interactive: true, tint: color)
    }
    @ViewBuilder
    func floatingGlass<S: Shape>(in shape: S, interactive: Bool = false, tint: Color? = nil) -> some View {
        if #available(iOS 26, macOS 26, *) {
            let style = Glass.regular.tint(tint)
            glassEffect(interactive ? style.interactive() : style, in: shape)
        } else {
            background(tint ?? Ink.panel, in: shape).overlay(shape.stroke(Ink.rule, lineWidth: 1))
        }
    }
}
