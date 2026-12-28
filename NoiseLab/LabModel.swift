import AVFoundation
import SwiftUI

@MainActor
final class LabModel: ObservableObject {
    enum Mode { case demo, live, held }
    @Published private(set) var mode = Mode.demo
    @Published private(set) var meter = Meter()
    @Published private(set) var lab = Interference()
    @Published private(set) var rate = Simulation.rate
    @Published private(set) var movement: Movement?
    @Published private(set) var labels: [SoundLabel]? = []
    @Published private(set) var starting = false
    @Published private(set) var restriction: String?
    @Published private(set) var offset: Double?
    @Published var weighted = true
    @Published var digital = false
    @Published var problem: String?
    private(set) var permissionDenied = false

    private var session: LiveInput?
    private var demo = Simulation()
    private var analyzer = SpectrumAnalyzer(rate: Simulation.rate)
    private var timer: Timer?
    private var startedLab = 0.0
    private var lastMotion = 0.0
    private var lastDisturbance = -10.0
    private var lastInput = 0.0
    private var resumeAfter = 0.0
    private var requestID = UUID()
    private var now: Double { ProcessInfo.processInfo.systemUptime }

    var inputName: String { session?.sensorName ?? (mode == .demo ? L("合成信号") : L("测量已停止")) }
    var scale: LevelScale { LevelScale(calibration: offset, digital: digital) }
    var unit: String { scale.unit(weighted: weighted) }
    var motionStatus: String {
        if mode == .demo { return L("模拟环境") }
        if mode != .live || lastMotion == 0 || now - lastMotion > 0.6 { return L("无运动数据") }
        return now - lastDisturbance < 1 ? L("手机移动中") : L("手机静止")
    }
    var labRestriction: String? {
        if mode == .held || starting { return L("请先开始测量或切换到演示") }
        if mode == .demo { return nil }
        if mode == .live {
            if let restriction { return restriction }
            if lastMotion == 0 || now - lastMotion > 0.6 { return L("等待运动传感器数据") }
            if now - lastDisturbance < 1 { return L("请保持手机静止") }
        }
        guard let hz = meter.latest.lockedHz, Interference.range.contains(hz) else {
            return L("等待 100–450 Hz 的稳定主音")
        }
        return nil
    }

    func startDemo() {
        stop()
        reset()
        rate = Simulation.rate
        mode = .demo
        demo = Simulation()
        analyzer = SpectrumAnalyzer(rate: rate)
        for _ in 0..<18 { demoFrame() }
        schedule(every: analyzer.interval)
    }

    func demoFrame() {
        let command = lab.command
        analyzer.consume(demo.chunk(command)) { spectrum in
            let amplitude = command.hz > 0 ? analyzer.amplitude(at: command.hz) : Phasor()
            self.receive(spectrum, hz: command.hz, amplitude: amplitude)
        }
    }

    func startLive() async {
        guard !starting else { return }
        stopLab()
        starting = true
        let id = UUID()
        requestID = id
        let allowed = await AVAudioApplication.requestRecordPermission()
        guard requestID == id else { return }
        starting = false
        permissionDenied = !allowed
        guard allowed else {
            problem = L("需要麦克风权限。请前往系统设置，允许 NoiseLab 访问麦克风，也可以继续使用模拟信号。")
            return
        }
        stop()
        let stream = LiveInput()
        stream.onFrame = { [weak self, weak stream] spectrum, hz, amplitude in
            DispatchQueue.main.async {
                guard let self, let stream, self.session === stream else { return }
                self.receive(spectrum, hz: hz, amplitude: amplitude)
            }
        }
        stream.onLabels = { [weak self, weak stream] labels in
            DispatchQueue.main.async {
                guard let self, let stream, self.session === stream, !self.lab.active,
                      self.now > self.resumeAfter else { return }
                self.labels = labels
                if let best = labels?.first {
                    self.meter.noteSource(best.id, confidence: best.confidence)
                }
            }
        }
        stream.onMotion = { [weak self, weak stream] movement in
            DispatchQueue.main.async {
                guard let self, let stream, self.session === stream else { return }
                self.lastMotion = self.now
                self.movement = movement
                if movement.disturbed {
                    self.lastDisturbance = self.now
                    self.stopLab(L("手机发生移动，已停声"))
                }
            }
        }
        stream.onStop = { [weak self, weak stream] message in
            DispatchQueue.main.async {
                guard let self, let stream, self.session === stream else { return }
                self.stop()
                self.problem = message
            }
        }
        do {
            try stream.start()
            reset()
            session = stream
            rate = stream.rate
            mode = .live
            lastInput = now
            restriction = stream.outputRestriction
            schedule(every: 0.1)
        } catch {
            stream.stop()
            problem = error.localizedDescription
        }
    }

    private func schedule(every interval: Double) {
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func tick() {
        switch mode {
        case .demo: demoFrame()
        case .live:
            if now - lastInput > 1.5 {
                stop()
                problem = L("麦克风没有返回数据，请重新开始测量。")
                return
            }
            if restriction != session?.outputRestriction { restriction = session?.outputRestriction }
            if lab.active {
                if let restriction { stopLab(restriction) }
                if now - lastMotion > 0.6 { stopLab(L("运动数据中断，已停声")) }
                if now - lastInput > 0.35 { stopLab(L("输入中断，已停声")) }
                if now - startedLab >= Interference.timeout { stopLab(L("计时结束，已停声")) }
            }
        case .held: break
        }
    }

    private func receive(_ frame: Spectrum, hz: Double, amplitude: Phasor) {
        lastInput = now
        let dt = Double(SpectrumAnalyzer.hop) / rate
        meter.update(frame, interval: dt, include: !lab.active && now >= resumeAfter)
        guard lab.active, hz == lab.target else { return }
        if let issue = session?.outputRestriction { stopLab(issue); return }
        lab.tick(amplitude, spectrum: frame, dt: dt)
        session?.send(lab.command)
        if !lab.active { resumeAfter = now + 0.5 }
    }

    func beginLab() {
        guard !starting, !lab.active else { return }
        // A completed trial temporarily removes the synthetic peak. Rebuild
        // the virtual room for a repeat without touching any live audio.
        if mode == .demo && meter.latest.lockedHz == nil { startDemo() }
        guard labRestriction == nil, session?.outputRestriction == nil else { return }
        lab.begin(with: meter.latest)
        startedLab = now
        session?.send(lab.command)
    }

    func stopLab(_ reason: String = L("已手动停止")) {
        guard lab.active else { return }
        session?.send(ToneCommand())
        lab.stop(reason)
        resumeAfter = now + 0.5
    }

    func calibrate(reference: Double) {
        guard mode == .live, !lab.active, now - lastDisturbance > 3,
              let delta = meter.calibrationOffset(referenceDB: reference) else {
            problem = L("请保持手机静止，让参考声连续稳定至少 3 秒，电平波动需小于 2 dB。")
            return
        }
        digital = false
        offset = delta
    }

    func clearCalibration() { offset = nil }

    func stop() {
        requestID = UUID()
        starting = false
        stopLab()
        timer?.invalidate()
        timer = nil
        session?.stop()
        session = nil
        mode = .held
        movement = nil
        restriction = nil
    }

    private func reset() {
        lab = Interference()
        meter = Meter()
        labels = []
        offset = nil
        lastMotion = 0
        lastDisturbance = -10
        resumeAfter = 0
    }
}
