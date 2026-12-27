import SwiftUI

struct Experiment: View {
    @ObservedObject var model: LabModel
    private var lab: Interference { model.lab }
    private var demo: Bool { model.mode == .demo }
    private var change: String {
        guard let change = lab.changeDB else { return "—" }
        return String(format: "%+.1f", change)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .lastTextBaseline) {
                Text(L("干涉实验")).font(.title.bold()).lineLimit(1).minimumScaleFactor(0.75)
                Spacer()
                Text(demo ? L("无声模拟") : L("单点 · 窄带"))
                    .font(.subheadline.weight(.medium)).foregroundStyle(demo ? Ink.lime : Ink.orange)
            }
            VStack(spacing: 22) {
                HStack {
                    Text(L(lab.stage.rawValue)).font(.headline)
                    Spacer()
                    Text("\(decimal(min(lab.elapsed, Interference.timeout))) / 8 s")
                        .monospacedDigit().font(.subheadline).foregroundStyle(Ink.faint)
                }
                ZStack {
                    Circle().stroke(Ink.rule, lineWidth: 9)
                    Circle().trim(from: 0, to: min(1, lab.elapsed / Interference.timeout))
                        .stroke(Ink.lime, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 4) {
                        Text(lab.active ? L("实时变化") : L("目标音变化")).font(.caption.weight(.medium)).foregroundStyle(Ink.faint)
                        Text(change).font(.system(size: 42, weight: .semibold, design: .rounded))
                            .monospacedDigit().minimumScaleFactor(0.5).lineLimit(1).frame(width: 160)
                            .foregroundStyle((lab.changeDB ?? 0) > 0 ? Ink.orange : .white)
                        Text("dB").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.faint)
                    }
                }.frame(width: 194, height: 194)
                HStack {
                    let hz = lab.target > 0 ? lab.target : (model.meter.latest.lockedHz ?? 0)
                    Readout(title: L("目标频率 · Hz"), value: hz > 0 ? decimal(hz) : "—")
                    Rectangle().fill(Ink.rule).frame(width: 1, height: 34)
                    Readout(title: L("基线 · dBFS"), value: lab.baseDB.map(decimal) ?? "—")
                }
                if lab.active {
                    Text(demo ? L("正在模拟声路，不会发声") : L("保持手机静止，点击下方按钮随时停声"))
                        .foregroundStyle(Ink.lime).font(.subheadline)
                } else if !lab.message.isEmpty {
                    Text(lab.message).font(.subheadline).foregroundStyle(Ink.lime)
                } else {
                    Text(model.labRestriction ?? L("已锁定稳定主音")).font(.subheadline)
                        .foregroundStyle(model.labRestriction == nil ? Ink.lime : Ink.orange)
                }
            }.panel()
            VStack(alignment: .leading, spacing: 9) {
                Label(demo ? L("如何解读模拟结果") : L("仅在固定位置尝试"), systemImage: "info.circle")
                    .font(.headline).foregroundStyle(.white)
                Text(demo ? L("用虚拟扬声器抵消 180 Hz 的模拟嗡声。负值表示虚拟麦克风处的目标音变弱，不能预测真机效果。")
                     : L("将手机放在桌上，远离耳朵。适合 100–450 Hz 的持续嗡声。探测和调节时声音可能变响，其他位置也可能增响。"))
                Text(L("只比较指定频率在麦克风处的电平。实验期间暂停累计声级统计。"))
                if !lab.active, !lab.message.isEmpty, let reason = model.labRestriction {
                    Text(reason).foregroundStyle(Ink.orange)
                }
            }.font(.subheadline).foregroundStyle(Ink.faint).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }
}
