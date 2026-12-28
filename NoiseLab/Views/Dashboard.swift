import SwiftUI

enum Page: String, CaseIterable {
    case level = "监测", composition = "构成", experiment = "实验", journal = "历史"
    var icon: String {
        switch self {
        case .level: return "gauge.with.dots.needle.50percent"
        case .composition: return "waveform"
        case .experiment: return "tuningfork"
        case .journal: return "clock.arrow.circlepath"
        }
    }
}

struct Dashboard: View {
    @ObservedObject var model: LabModel
    @StateObject private var book = HistoryBook()
    @Environment(\.scenePhase) private var phase
    @State var page = Page.level
    @State private var settings = false
    @State private var sources = false
    @State private var confirmSound = false
    @State private var showRequirements = false
    @Namespace private var tabs
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sourceName: String {
        switch model.mode {
        case .demo: return L("模拟信号")
        case .live: return L("实测中")
        case .held: return L("已暂停")
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 751
            VStack(spacing: 0) {
                header.padding(.horizontal, 22).frame(height: compact ? 55 : 65)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        switch page {
                        case .level:
                            Monitor(model: model, detail: { page = .composition }, compact: compact)
                        case .composition:
                            Composition(model: model)
                        case .experiment:
                            Experiment(model: model)
                        case .journal:
                            Journal(book: book, weighted: model.weighted, digital: model.digital)
                        }
                    }
                    .padding(.horizontal, 22).padding(.top, compact ? 5 : 10).padding(.bottom, 14)
                    .frame(maxWidth: .infinity)
                }.id(page)
                if let notice = book.notice {
                    Text(notice).font(.footnote.weight(.medium)).foregroundStyle(Ink.cyan)
                        .multilineTextAlignment(.center).padding(.horizontal, 18).padding(.vertical, 4)
                }
                primaryButton.disabled(book.saving).padding(.horizontal, 22).padding(.top, 5).padding(.bottom, compact ? 8 : 12)
                HStack(spacing: 0) {
                    ForEach(Page.allCases, id: \.self) { tab in
                        Button {
                            if page != tab { model.stopLab(L("切换页面，已停声")) }
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) { page = tab }
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: tab.icon).font(.system(size: 21, weight: .medium)).frame(height: 23)
                                Text(L(tab.rawValue)).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .foregroundStyle(page == tab ? Ink.lime : Ink.faint)
                            .frame(maxWidth: .infinity, minHeight: compact ? 48 : 54)
                            .background {
                                if page == tab {
                                    Capsule().fill(Ink.lime.opacity(0.115))
                                        .matchedGeometryEffect(id: "selected", in: tabs)
                                }
                            }
                            .contentShape(Capsule())
                        }.accessibilityAddTraits(page == tab ? .isSelected : [])
                    }
                }
                .padding(5).floatingGlass(in: Capsule())
                .padding(.horizontal, 22).padding(.bottom, 6)
            }
        }
        .background {
            ZStack {
                Ink.background
                RadialGradient(colors: [Ink.lime.opacity(0.056), .clear],
                               center: .topLeading, startRadius: 0, endRadius: 375)
                RadialGradient(colors: [Ink.cyan.opacity(0.045), .clear],
                               center: .bottomTrailing, startRadius: 0, endRadius: 270)
            }.ignoresSafeArea()
        }
        .foregroundStyle(.white).buttonStyle(.plain).preferredColorScheme(.dark)
        #if DEBUG && targetEnvironment(simulator)
        .onAppear {
            switch UserDefaults.standard.string(forKey: "DemoPage") {
            case "composition": page = .composition
            case "experiment": page = .experiment
            case "history", "hotspots": page = .journal
            default: break
            }
        }
        #endif
        .onAppear { book.open() }
        .onChange(of: phase) { _, phase in
            if phase == .active { book.reload() }
        }
        .sheet(isPresented: $settings) { Preferences(model: model, book: book) }
        .alert(L("测量历史"), isPresented: Binding(get: { book.problem != nil },
                                             set: { if !$0 { book.problem = nil } })) {
            Button(L("知道了")) { book.problem = nil }
        } message: { Text(book.problem ?? "") }
        .confirmationDialog(L("切换输入将重置本次统计和校准"), isPresented: $sources, titleVisibility: .visible) {
            if model.mode != .live {
                Button(L("开始麦克风实测")) { Task { await model.startLive() } }
            }
            if model.mode != .demo {
                Button(L("使用模拟信号（不发声）")) { model.startDemo() }
            }
            Button(L("取消"), role: .cancel) {}
        }
        .alert(L("实验准备"), isPresented: $showRequirements) {
            Button(L("切换输入")) { sources = true }
            Button(L("知道了"), role: .cancel) {}
        } message: {
            Text([model.labRestriction ?? L("已锁定稳定主音"),
                  L("请把手机放稳，用另一台设备低音量持续播放 180 Hz 纯音，等待约 2 秒。说话声和普通环境噪声通常无法锁定。也可切换到无声模拟。")].joined(separator: "\n\n"))
        }
        .alert(L("启动内置扬声器？"), isPresented: $confirmSound) {
            Button(L("取消"), role: .cancel) {}
            Button(L("开始 8 秒实验")) {
                guard model.mode == .live else { return }
                model.beginLab()
                if !model.lab.active { showRequirements = true }
            }
        } message: {
            Text(L("请先调低音量，把手机放远，勿贴耳。探测音和干涉音可能使声音增强。实验只评估手机麦克风处的目标频率。"))
        }
        .alert(L("测量提示"), isPresented: Binding(get: { model.problem != nil },
                                             set: { if !$0 { model.problem = nil } })) {
            Button(L("知道了")) { model.problem = nil }
            #if os(iOS)
            if model.permissionDenied {
                Button(L("前往设置")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
            #endif
        } message: { Text(model.problem ?? "") }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Wordmark().lineLimit(1).minimumScaleFactor(0.78)
            Spacer()
            Button {
                model.stopLab()
                sources = true
            } label: {
                HStack(spacing: 6) {
                    Circle().fill(model.mode == .live ? Ink.lime : (model.mode == .demo ? Ink.orange : Ink.faint))
                        .frame(width: 7, height: 7)
                    Text(sourceName).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(Ink.faint)
                }.padding(.horizontal, 11).frame(height: 37).floatingGlass(in: Capsule(), interactive: true).frame(minHeight: 44)
            }.disabled(model.starting).accessibilityHint(L("切换输入"))
            Button {
                model.stopLab()
                settings = true
            } label: {
                Image(systemName: "slider.horizontal.3").font(.system(size: 19, weight: .medium))
                    .frame(width: 40, height: 40).floatingGlass(in: Circle(), interactive: true).frame(minHeight: 44)
            }.accessibilityLabel(L("测量设置"))
        }
    }

    @ViewBuilder private var primaryButton: some View {
        if page == .experiment && model.mode != .held {
            if model.lab.active {
                Button { model.stopLab() } label: {
                    Label(model.mode == .demo ? L("停止模拟") : L("立即停声"), systemImage: "stop.fill")
                        .callToAction(color: Ink.orange)
                }
            } else if model.mode == .live && model.labRestriction != nil {
                Button { showRequirements = true } label: {
                    Label(L("查看启动条件"), systemImage: "checklist").callToAction(color: Ink.cyan)
                }
            } else {
                Button {
                    if model.mode == .demo { model.beginLab() } else { confirmSound = true }
                } label: {
                    Label(model.mode == .demo ? L("运行无声模拟") : L("开始干涉实验"), systemImage: "play.fill")
                        .callToAction(color: model.labRestriction == nil ? Ink.lime : Ink.faint)
                }.disabled(model.labRestriction != nil)
            }
        } else if model.mode == .live {
            Button {
                let meter = model.meter
                let offset = model.offset
                model.stop()
                book.save(meter: meter, calibration: offset)
            } label: {
                Label(L("停止并保存"), systemImage: "stop.fill").callToAction(color: Ink.orange)
            }
        } else {
            Button {
                if page == .journal { page = .level }
                Task { await model.startLive() }
            } label: {
                Label(model.starting ? L("正在连接麦克风") : L("开始实测"), systemImage: "mic.fill").callToAction()
            }.disabled(model.starting)
        }
    }
}

struct Preferences: View {
    @ObservedObject var model: LabModel
    @ObservedObject var book: HistoryBook
    @State private var reference = ""
    @Environment(\.dismiss) private var dismiss
    private var referenceDB: Double? {
        guard let value = Double(reference.replacingOccurrences(of: ",", with: ".")),
              (30...110).contains(value) else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    MeasurementChoice(title: L("声级计权"), first: L("未计权"), second: L("A 计权"),
                                      selection: $model.weighted)
                    if model.offset == nil {
                        MeasurementChoice(title: L("声级显示"), first: L("环境分贝"), second: L("原始 dBFS"),
                                          selection: $model.digital)
                    }
                } header: { Text(L("声级显示")) } footer: {
                    Text(L("默认显示 A 计权环境声级。约 20 dB(A) 很安静，约 60 dB(A) 接近日常交谈。手机底噪会影响安静环境的读数。"))
                    Text(L("未校准时按通用偏移量 +120 dB 粗估，可能与实际声级相差较大。实测时声音突增至少 6 dB，青色刻度会保留最近 2 秒的最大升幅。"))
                    Text(L("A 计权会降低低频的权重。频谱和干涉实验始终使用未计权输入。"))
                }
                Section {
                    LabeledContent(L("当前单位"), value: model.unit)
                    if model.mode == .live {
                        HStack {
                            TextField(L("参考声级") + " (30–110)", text: $reference)
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                            Text("dB SPL").foregroundStyle(Ink.faint)
                        }
                        Button(L("用最近 3 秒校准")) {
                            guard let referenceDB else { return }
                            model.calibrate(reference: referenceDB)
                            dismiss()
                        }.disabled(referenceDB == nil)
                        if model.offset != nil {
                            Button(L("清除校准"), role: .destructive) { model.clearCalibration() }
                        }
                    }
                } header: { Text(L("参考校准")) } footer: {
                    Text(L("要估算环境声压级，实测时将参考声级计放在手机旁，使用稳定的 1 kHz 声源，输入参考仪表的未计权读数。校准只对本次测量有效，估算值不能用于合规检测。"))
                }
                Section(L("测量历史")) { HistoryOptions(book: book) }
                Section(L("隐私与实验")) {
                    Text(L("音频只在本机内存中分析，不保存录音。运动传感器用于提示手持干扰，并在手机移动时中止发声。"))
                    Text(L("模拟信号不访问麦克风或扬声器。真机实验只允许内置扬声器短时发声。"))
                    Link(L("隐私政策"), destination: URL(string: "https://renaesop.github.io/noiselab/privacy/")!)
                    Link(L("帮助与支持"), destination: URL(string: "https://renaesop.github.io/noiselab/")!)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(L("测量设置"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("完成")) { dismiss() }
                }
            }
        }.tint(Ink.lime).preferredColorScheme(.dark)
        #if os(macOS)
        .frame(width: 400, height: 580)
        #endif
    }
}
