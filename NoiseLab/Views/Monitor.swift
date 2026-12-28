import SwiftUI

struct Monitor: View {
    @ObservedObject var model: LabModel
    let detail: () -> Void
    let compact: Bool

    private var meter: Meter { model.meter }

    var body: some View {
        let scale = model.scale
        let hasInput = meter.duration > 0 && meter.current.db(model.weighted) > -120
        let current = scale.value(meter.current.db(model.weighted))
        let highest = scale.value(meter.highest.db(model.weighted))
        let average = scale.value(meter.average.db(model.weighted))
        VStack(spacing: compact ? 12 : 20) {
            LevelDial(level: current, scale: scale, unit: model.unit, weighted: model.weighted,
                      hasInput: hasInput, clipped: meter.latest.clipped, demo: model.mode == .demo,
                      rise: model.mode == .live ? meter.recentRise(weighted: model.weighted) : nil)
                .frame(height: compact ? 202 : 245)
            HStack(spacing: 0) {
                Readout(title: L("能量平均"), value: meter.average.db(model.weighted) > -120 ? scale.formatted(average) : "—")
                Rectangle().fill(Ink.rule).frame(width: 1, height: 34)
                Readout(title: L("最高声级"), value: meter.highest.db(model.weighted) > -120 ? scale.formatted(highest) : "—")
                Rectangle().fill(Ink.rule).frame(width: 1, height: 34)
                Readout(title: L("主频 · Hz"), value: frequencyLabel(meter.latest.dominant))
            }
            Button(action: detail) {
                VStack(spacing: 15) {
                    HStack {
                        Text(L("实时频谱")).font(.headline)
                        Spacer()
                        Text(meter.latest.character).font(.subheadline).foregroundStyle(Ink.faint)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Ink.faint)
                    }
                    TraceView(bars: meter.latest.bars).frame(height: compact ? 79 : 105)
                }.panel()
            }
            .accessibilityHint(L("查看频谱和可能的声源"))
            .buttonStyle(.plain)
            HStack {
                Label(model.motionStatus, systemImage: model.mode == .demo ? "waveform" : "gyroscope")
                Spacer()
                Label(timeText, systemImage: "timer").monospacedDigit()
            }.font(.system(size: 13, weight: .medium)).foregroundStyle(Ink.faint).padding(.horizontal, 6)
        }
    }

    private var timeText: String {
        let seconds = Int(meter.duration)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}

struct Composition: View {
    @ObservedObject var model: LabModel
    private let names = [L("低频"), L("中频"), L("高频")]
    private let ranges = ["20–250 Hz", "250 Hz–2 kHz", "2–20 kHz"]
    private var meter: Meter { model.meter }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .lastTextBaseline) {
                Text(L("声音构成")).font(.title.bold())
                Spacer()
                Text(meter.latest.character).font(.subheadline).foregroundStyle(Ink.lime)
            }
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(L("频谱")).font(.headline)
                    Spacer()
                    Text(L("拖动查看频带")).font(.caption).foregroundStyle(Ink.faint)
                }
                TraceView(bars: meter.latest.bars, inspect: true).frame(height: 156)
            }.panel()
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(L("频带能量")).font(.headline)
                    Spacer()
                    Text(L("未计权")).font(.caption).foregroundStyle(Ink.faint)
                }
                GeometryReader { proxy in
                    HStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { i in
                            Ink.bands[i].frame(width: proxy.size.width * meter.latest.fractions[i])
                        }
                    }
                }.frame(height: 10).background(Ink.rule).clipShape(Capsule())
                ForEach(0..<3, id: \.self) { i in
                    HStack(spacing: 10) {
                        Circle().fill(Ink.bands[i]).frame(width: 8, height: 8)
                        Text(names[i]).font(.subheadline.weight(.medium))
                        Text(ranges[i]).font(.caption).foregroundStyle(Ink.faint)
                        Spacer()
                        Text(bandPercentage(meter.latest.fractions[i]))
                            .monospacedDigit().font(.subheadline.weight(.semibold))
                    }.accessibilityElement(children: .combine)
                }
            }.panel()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L("可能的声源")).font(.headline)
                    Spacer()
                    Image(systemName: "waveform.badge.magnifyingglass").foregroundStyle(Ink.lime)
                }
                if model.mode == .demo {
                    Text(L("模拟输入由 180 Hz 基音、谐波和宽带底噪组成。开始实测后，可在本机识别环境声源。"))
                } else if let labels = model.labels {
                    if labels.isEmpty {
                        Text(L("尚未识别出明确声源。"))
                    } else {
                        ForEach(labels) { item in
                            HStack {
                                Text(item.name).foregroundStyle(.white)
                                Spacer()
                                Text(String(format: "%.0f%%", item.confidence * 100)).monospacedDigit()
                            }
                        }
                        Text(L("百分比是模型置信度，与上方的声音能量占比不同。")).font(.caption)
                    }
                } else {
                    Text(L("当前设备无法运行声音分类，频谱分析仍可用。"))
                }
            }
            .font(.subheadline).foregroundStyle(Ink.faint).frame(maxWidth: .infinity, alignment: .leading).panel()
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("声级变化")).font(.headline)
                    Spacer()
                    Text(String(format: L("最近 %d 秒"), Int(ceil(Double(meter.history.count) * meter.interval))))
                        .font(.caption).foregroundStyle(Ink.faint)
                }
                let scale = model.scale
                let values = meter.history.map { $0.db(model.weighted) }.filter { $0 > -120 }.map(scale.value)
                HistoryView(values: values)
                if let min = values.min(), let max = values.max() {
                    Text("\(scale.formatted(min)) – \(scale.formatted(max)) \(model.unit)").font(.caption.monospacedDigit())
                        .foregroundStyle(Ink.faint)
                }
            }.panel()
            VStack(alignment: .leading, spacing: 12) {
                Text(L("传感器")).font(.headline).foregroundStyle(.white)
                LabeledContent(L("输入"), value: model.inputName)
                LabeledContent(L("采样率"), value: "\(decimal(model.rate / 1000)) kHz")
                LabeledContent(L("设备状态"), value: model.motionStatus)
                if let motion = model.movement {
                    LabeledContent(L("线性加速度"), value: String(format: "%.3f g", motion.acceleration))
                    LabeledContent(L("旋转速率"), value: String(format: "%.2f rad/s", motion.rotation))
                }
            }.font(.subheadline).foregroundStyle(Ink.faint).monospacedDigit().panel()
        }
    }
}
