import SwiftUI
import MapKit
import WeatherKit

private extension PlaceCell {
    var point: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
}

struct HistoryOptions: View {
    @ObservedObject var book: HistoryBook
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $book.attachArea) { Label(L("关联地点和天气"), systemImage: "location") }
            Text(L("停止并保存时单次定位，只保留约 0.001° 或更粗的网格。查看详情时用网格中心和时间向 Apple 查询天气。"))
                .font(.footnote).foregroundStyle(Ink.faint)
            Divider()
            Toggle(isOn: $book.useCloud) { Label(L("新记录存入 iCloud 云盘"), systemImage: "icloud") }
            Text(L("关闭后仅显示本机记录。已存入 iCloud 的记录会保留，可在同一 Apple 账户的设备上查看。"))
                .font(.footnote).foregroundStyle(Ink.faint)
        }.tint(Ink.lime)
    }
}

struct Journal: View {
    @ObservedObject var book: HistoryBook
    let weighted: Bool
    let digital: Bool
    @State private var showMap = false
    @State private var calibrated = false
    @State private var selected: StoredReading?
    @State private var expanded = false
    @State private var selectedCell: PlaceCell?
    @State private var days = 0
    @State private var choosingPeriod = false

    private var filtered: [StoredReading] {
        guard days > 0 else { return book.snapshot.items }
        let since = Date().addingTimeInterval(-Double(days) * 86_400)
        return book.snapshot.items.filter { $0.reading.date >= since }
    }
    var body: some View {
        LazyVStack(alignment: .leading, spacing: 15) {
            HStack {
                Text(L("测量历史")).font(.title.bold())
                Spacer()
                Button { book.reload() } label: {
                    Image(systemName: "arrow.clockwise").frame(width: 44, height: 44)
                }.accessibilityLabel(L("刷新"))
                // A system dialog keeps the choices stable while the live meter updates.
                Button { choosingPeriod = true } label: {
                    Text(days == 0 ? L("全部时间") : (days == 7 ? L("最近 7 天") : L("最近 30 天")))
                        .font(.subheadline).foregroundStyle(Ink.lime).frame(minHeight: 44)
                }
                .confirmationDialog(L("测量历史"), isPresented: $choosingPeriod, titleVisibility: .hidden) {
                    Button(L("全部时间")) { days = 0 }
                    Button(L("最近 7 天")) { days = 7 }
                    Button(L("最近 30 天")) { days = 30 }
                    Button(L("取消"), role: .cancel) {}
                }
            }
            MeasurementChoice(title: L("视图"), first: L("记录"), second: L("噪音热点"), selection: $showMap)
            DisclosureGroup(isExpanded: $expanded) {
                HistoryOptions(book: book).padding(.top, 12)
            } label: {
                HStack {
                    Label(book.useCloud ? L("本机与 iCloud") : L("仅本机"),
                          systemImage: book.useCloud ? "icloud" : "iphone")
                    Spacer()
                    Image(systemName: book.attachArea ? "location.fill" : "location.slash")
                    Text(book.attachArea ? L("已关联地点") : L("不附地点"))
                }.font(.subheadline)
            }.tint(Ink.lime).panel()
            if book.useCloud && !book.snapshot.cloudAvailable {
                Text(L("暂时无法访问 iCloud 云盘，将在本机保存。请检查系统中的 iCloud 云盘设置。")).font(.footnote).foregroundStyle(Ink.orange)
            }
            if book.snapshot.downloading { ProgressView(L("正在下载云端记录…")) }
            if book.snapshot.unreadable > 0 {
                Text(L("部分记录无法读取，原文件已保留。")).font(.footnote).foregroundStyle(Ink.orange)
            }
            #if DEBUG && targetEnvironment(simulator)
            if book.preview { Label(L("模拟信号"), systemImage: "waveform").foregroundStyle(Ink.orange).font(.caption) }
            #endif
            if showMap {
                spots
            } else if filtered.isEmpty {
                empty(icon: "clock.arrow.circlepath", title: L("暂无测量记录"),
                      message: L("开始实测后，点「停止并保存」。无声模拟和被打断的测量不会自动保存。"))
            } else {
                ForEach(filtered) { item in row(item) }
            }
        }
        .onAppear {
            book.reload()
            #if DEBUG && targetEnvironment(simulator)
            if UserDefaults.standard.string(forKey: "DemoPage") == "hotspots" { showMap = true }
            #endif
        }
        .sheet(item: $selected) { item in
            ReadingDetail(book: book, item: item, weighted: weighted, digital: digital)
        }
        .onChange(of: book.useCloud) { _, enabled in
            if !enabled { selected = nil; selectedCell = nil }
        }
    }

    private func empty(icon: String, title: String, message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 32)).foregroundStyle(Ink.lime)
            Text(title).font(.headline)
            Text(message).foregroundStyle(Ink.faint).font(.subheadline).multilineTextAlignment(.center)
        }.padding(.vertical, 18).frame(maxWidth: .infinity).panel()
    }

    private func row(_ item: StoredReading) -> some View {
        let r = item.reading
        let scale = r.scale(digital: digital)
        return Button { selected = item } label: {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    Text(r.date, format: .dateTime.year().month().day().hour().minute()).font(.subheadline)
                    Spacer()
                    if r.place != nil { Image(systemName: "location.fill").foregroundStyle(Ink.cyan) }
                    Image(systemName: item.cloud ? "icloud" : "iphone").foregroundStyle(Ink.faint)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Ink.faint)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(scale.formatted(r.mean(weighted: weighted, digital: digital))).font(.title.bold()).foregroundStyle(Ink.lime)
                    Text(scale.unit(weighted: weighted)).font(.caption)
                    Spacer()
                    Text(decimal(r.duration) + " s").font(.subheadline).foregroundStyle(Ink.faint)
                }.monospacedDigit()
                BandBreakdown(shares: r.bandShare)
            }.panel()
        }.buttonStyle(.plain)
    }

    @ViewBuilder private var spots: some View {
        let located = filtered.filter { $0.reading.place != nil }
        if located.isEmpty {
            empty(icon: "map", title: L("暂无带地点的记录"),
                  message: L("开启「关联地点和天气」，在不同位置分别实测并保存，即可查看个人热点。"))
        } else {
            let hasBoth = Set(located.map { $0.reading.calibration != nil }).count == 2
            let useCalibration = hasBoth ? calibrated : located[0].reading.calibration != nil
            let ranked = NoiseSpot.ranked(located.map(\.reading), calibrated: useCalibration, weighted: weighted)
            // Calibrated spots already include the individual offsets in the energy sum.
            let scale = LevelScale(calibration: useCalibration ? 0 : nil, digital: digital)
            if hasBoth {
                MeasurementChoice(title: L("校准状态"), first: L("未校准"), second: L("已校准"),
                                  selection: $calibrated)
            }
            NoiseMap(spots: ranked, scale: scale, selected: $selectedCell)
                .frame(height: 244).clipShape(RoundedRectangle(cornerRadius: 24))
                .id(ranked.map(\.id))
            Text(L("仅显示个人记录。按时长合并声能，标记为保存时的大致地点。不同设备或移动中的读数不宜直接比较。"))
                .font(.footnote).foregroundStyle(Ink.faint)
            Text(scale.unit(weighted: weighted)).font(.caption.bold()).foregroundStyle(Ink.lime)
            ForEach(ranked) { spot in
                Button {
                    selectedCell = selectedCell == spot.place ? nil : spot.place
                } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(spot.place.coordinateText).font(.subheadline.monospacedDigit())
                                Text(String(format: L("%d 次测量"), spot.records.count)).font(.caption).foregroundStyle(Ink.faint)
                            }
                            Spacer()
                            Text(scale.formatted(scale.value(spot.meanDB))).font(.title2.bold()).foregroundStyle(Ink.lime)
                            Image(systemName: selectedCell == spot.place ? "chevron.up" : "chevron.down").font(.caption)
                        }
                        BandBreakdown(shares: spot.bandShare)
                        SourceHints(counts: spot.sourceHits)
                    }.panel()
                }.buttonStyle(.plain)
                if selectedCell == spot.place {
                    ForEach(located.filter { $0.reading.place == spot.place && ($0.reading.calibration != nil) == useCalibration }) {
                        row($0).padding(.leading, 14)
                    }
                }
            }
        }
    }
}

private struct NoiseMap: View {
    let spots: [NoiseSpot]
    let scale: LevelScale
    @Binding var selected: PlaceCell?
    var body: some View {
        Map(interactionModes: [.pan, .zoom]) {
            ForEach(spots) { spot in
                let color = spot.id == spots.first?.id && spots.count > 1 ? Ink.orange : Ink.cyan
                MapCircle(center: spot.place.point, radius: spot.place.radius)
                    .foregroundStyle(color.opacity(0.18))
                Annotation(spot.place.coordinateText, coordinate: spot.place.point) {
                    Button {
                        selected = spot.place
                    } label: {
                        Text(scale.formatted(scale.value(spot.meanDB))).font(.caption.bold().monospacedDigit())
                            .foregroundStyle(Ink.background).padding(8)
                            .background(selected == spot.place ? Ink.lime : color, in: Capsule())
                            .overlay(Capsule().stroke(.white.opacity(0.75), lineWidth: 1))
                    }.buttonStyle(.plain)
                }.annotationTitles(.hidden)
            }
        }.mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
    }
}

private struct SourceHints: View {
    let counts: [String: Int]
    var body: some View {
        let names = counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(3).map { SoundLabel($0.key, 1).name }
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text(L("常见声源线索")).font(.caption).foregroundStyle(Ink.faint)
                Text(names.joined(separator: " · ")).font(.subheadline)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct BandBreakdown: View {
    let shares: [Double]
    private let bands = [L("低频"), L("中频"), L("高频")]
    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { proxy in
                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { i in
                        Ink.bands[i].frame(width: proxy.size.width * shares[i])
                    }
                }
            }.frame(height: 7).background(Ink.rule).clipShape(Capsule())
            HStack {
                ForEach(0..<3, id: \.self) { i in
                    Text(bands[i] + " " + bandPercentage(shares[i]))
                        .foregroundStyle(Ink.bands[i]).lineLimit(1).minimumScaleFactor(0.75)
                    if i != 2 { Spacer(minLength: 3) }
                }
            }.font(.caption.monospacedDigit())
        }
    }
}

private struct ReadingDetail: View {
    @ObservedObject var book: HistoryBook
    let item: StoredReading
    let weighted: Bool
    let digital: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var deleting = false
    var body: some View {
        let r = item.reading
        let scale = r.scale(digital: digital)
        let unit = scale.unit(weighted: weighted)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(r.date.formatted(date: .long, time: .standard)).font(.headline)
                    VStack(spacing: 12) {
                        LabeledContent(L("能量平均"), value: scale.formatted(r.mean(weighted: weighted, digital: digital)) + " " + unit)
                        LabeledContent(L("最高声级"), value: scale.formatted(r.peak(weighted: weighted, digital: digital)) + " " + unit)
                        LabeledContent(L("有效时长"), value: decimal(r.duration) + " s")
                        LabeledContent(L("未计权峰值时的主频"), value: frequencyLabel(r.dominantAtPeak) + " Hz")
                        if r.clipped { Text(L("输入削波")).foregroundStyle(Ink.orange) }
                        Divider()
                        Text(L("频带能量")).font(.headline)
                        BandBreakdown(shares: r.bandShare)
                        Text(L("未计权")).font(.caption).foregroundStyle(Ink.faint)
                        SourceHints(counts: r.sourceHits)
                        if !r.sourceHits.isEmpty {
                            Text(L("声源按识别次数排序，不代表能量占比。")).font(.caption).foregroundStyle(Ink.faint)
                        }
                    }.monospacedDigit().panel()
                    if let place = r.place {
                        LabeledContent(L("大致地点"), value: place.coordinateText).font(.subheadline)
                        LocalWeather(place: place, date: r.date)
                    }
                    if !item.cloud && book.useCloud && book.snapshot.cloudAvailable {
                        Button(L("移入 iCloud 云盘")) { book.move(item); dismiss() }
                    }
                    Button(L("删除记录"), role: .destructive) { deleting = true }
                        .frame(maxWidth: .infinity, minHeight: 48)
                }.padding()
            }.background(Ink.background)
            .navigationTitle(L("测量详情"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(L("完成")) { dismiss() } }
            }
            .confirmationDialog(item.cloud ? L("从 iCloud 和同步设备删除此记录？") : L("删除这条本机记录？"),
                                isPresented: $deleting, titleVisibility: .visible) {
                Button(L("删除记录"), role: .destructive) { book.remove(item); dismiss() }
                Button(L("取消"), role: .cancel) {}
            }
        }.tint(Ink.lime).preferredColorScheme(.dark)
    }
}

private struct LocalWeather: View {
    let place: PlaceCell
    let date: Date
    @State private var result: (HourWeather, WeatherAttribution)?
    @State private var unavailable = false
    @State private var retry = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Label(L("测量时段天气"), systemImage: "cloud.sun").font(.headline)
            if let (hour, attribution) = result {
                HStack {
                    Image(systemName: hour.symbolName).symbolRenderingMode(.multicolor).font(.title)
                    Text(hour.condition.description)
                    Spacer()
                    Text(decimal(hour.temperature.converted(to: .celsius).value) + " °C").font(.title2.bold())
                }
                LabeledContent(L("风速"), value: decimal(hour.wind.speed.converted(to: .metersPerSecond).value) + " m/s")
                LabeledContent(L("小时降水量"), value: decimal(hour.precipitationAmount.converted(to: .millimeters).value) + " mm")
                LabeledContent(L("相对湿度"), value: hour.humidity.formatted(.percent.precision(.fractionLength(0))))
                Text(L("强风可能导致麦克风风噪。天气用于对照，不能单独证明噪音来源。"))
                    .font(.footnote).foregroundStyle(Ink.faint)
                Link(destination: attribution.legalPageURL) {
                    HStack {
                        AsyncImage(url: attribution.combinedMarkLightURL) { phase in
                            if let image = phase.image { image.resizable().scaledToFit() }
                            else { Text(attribution.serviceName) }
                        }.frame(width: 102, height: 20)
                        Spacer()
                        Text(L("天气数据来源")).underline()
                    }.font(.footnote)
                }
            } else if unavailable {
                Text(L("暂时无法获取该时段天气，测量记录不受影响。")).font(.subheadline).foregroundStyle(Ink.faint)
                Button(L("重试")) { retry += 1 }.foregroundStyle(Ink.lime)
            } else { ProgressView(L("正在获取天气…")) }
        }.panel().task(id: retry) {
            unavailable = false
            do {
                let interval = MeasurementRecord.weatherWindow(at: date)
                let service = WeatherService.shared
                let location = CLLocation(latitude: place.latitude, longitude: place.longitude)
                async let source = service.attribution
                let forecast = try await service.weather(for: location, including:
                    .hourly(startDate: interval.start, endDate: interval.end))
                guard let match = forecast.forecast.first(where: { $0.date <= date && date.timeIntervalSince($0.date) < 3600 })
                else { unavailable = true; return }
                let credit = try await source
                try Task.checkCancellation()
                result = (match, credit)
            } catch { if !Task.isCancelled { unavailable = true } }
        }
    }
}
