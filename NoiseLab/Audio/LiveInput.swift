import AVFoundation
import CoreMotion
import Foundation
import os

enum CaptureError: LocalizedError {
    case unavailable, route
    var errorDescription: String? {
        switch self {
        case .unavailable: return L("没有可用的麦克风输入，请检查音频设备。")
        case .route: return L("请断开外接音频设备，使用 iPhone 内置麦克风。")
        }
    }
}

/// One AVAudioEngine and one stream lifetime per explicit start. Analysis never
/// queues unbounded work onto the tap or stores audio outside the live session.
final class LiveInput {
    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "NoiseLab.analysis", qos: .userInitiated)
    private let slots = DispatchSemaphore(value: 4)
    private let frequency = OSAllocatedUnfairLock(initialState: 0.0)
    private var renderer: ToneRenderer?
    private var classifier: SoundLabels?
    private var tokens: [NSObjectProtocol] = []
    private var hasTap = false
    private(set) var rate = 0.0
    private(set) var sensorName = L("麦克风")
    #if os(iOS)
    private let session = AVAudioSession.sharedInstance()
    private let motion = CMMotionManager()
    private var startedRoute: AVAudioSessionRouteDescription?
    #endif

    var onFrame: ((Spectrum, Double, Phasor) -> Void)?
    var onLabels: (([SoundLabel]?) -> Void)?
    var onMotion: ((Movement) -> Void)?
    var onStop: ((String) -> Void)?

    var outputRestriction: String? {
        #if os(iOS) && !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
        let route = session.currentRoute
        guard route.inputs.count == 1, route.inputs.first?.portType == .builtInMic,
              route.outputs.count == 1, route.outputs.first?.portType == .builtInSpeaker else {
            return L("仅支持内置麦克风和扬声器")
        }
        if session.outputVolume == 0 { return L("请用侧键打开少量媒体音量") }
        if session.outputVolume > 0.25 { return L("请将媒体音量调至 25% 以内") }
        if !engine.isRunning { return L("音频引擎已停止") }
        return nil
        #else
        return L("扬声器实验需要 iPhone 真机，可切换至模拟信号")
        #endif
    }

    func start() throws {
        #if os(iOS)
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
        try? session.setPreferredSampleRate(48_000)
        try? session.setPreferredIOBufferDuration(0.01)
        try session.setActive(true)
        #if !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
        guard session.currentRoute.inputs.first?.portType == .builtInMic else { throw CaptureError.route }
        #endif
        sensorName = session.currentRoute.inputs.first?.portName ?? L("内置麦克风")
        #endif
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        rate = format.sampleRate
        guard rate >= 16_000, format.channelCount > 0, format.commonFormat == .pcmFormatFloat32,
              !format.isInterleaved, let mono = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)
        else { throw CaptureError.unavailable }

        #if os(iOS) && !targetEnvironment(simulator) && !targetEnvironment(macCatalyst)
        let oscillator = ToneRenderer(rate: rate)
        renderer = oscillator
        let source = AVAudioSourceNode(format: mono) { _, _, frames, list in
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard buffers.count == 1, let data = buffers[0].mData else { return kAudio_ParamError }
            oscillator.render(data.assumingMemoryBound(to: Float.self), count: Int(frames))
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: mono)
        #endif

        let analyzer = SpectrumAnalyzer(rate: rate)
        let labels = SoundLabels(format: mono)
        classifier = labels
        labels.onLabels = onLabels
        labels.start()
        let stream = StreamClock()
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, time in
            guard let self, let channel = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            guard self.slots.wait(timeout: .now()) == .success else {
                self.onStop?(L("音频处理超时，已停止测量"))
                return
            }
            let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
            let position = time.sampleTime
            self.queue.async { [weak self] in
                guard let self else { return }
                defer { self.slots.signal() }
                if let expected = stream.expected, expected != position {
                    self.onStop?(L("输入信号中断，请重新测量"))
                    return
                }
                stream.expected = position + Int64(samples.count)
                labels.push(samples, position: position)
                analyzer.consume(samples) { spectrum in
                    let hz = self.frequency.withLock { $0 }
                    let amplitude = hz > 0 ? analyzer.amplitude(at: hz) : Phasor()
                    self.onFrame?(spectrum, hz, amplitude)
                }
            }
        }
        hasTap = true
        engine.prepare()
        try engine.start()
        #if os(iOS)
        startedRoute = session.currentRoute
        #endif
        listen(.AVAudioEngineConfigurationChange, object: engine)
        #if os(iOS)
        listen(AVAudioSession.interruptionNotification, object: session)
        listen(AVAudioSession.routeChangeNotification, object: session)
        listen(AVAudioSession.mediaServicesWereResetNotification, object: nil)
        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 0.10
            motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
                guard let data else { return }
                let a = data.userAcceleration
                let r = data.rotationRate
                self?.onMotion?(Movement(acceleration: sqrt(a.x*a.x + a.y*a.y + a.z*a.z),
                                         rotation: sqrt(r.x*r.x + r.y*r.y + r.z*r.z)))
            }
        }
        #endif
    }

    func send(_ command: ToneCommand) {
        classifier?.setExperimentActive(command.hz != 0)
        frequency.withLock { $0 = command.hz }
        renderer?.submit(command)
    }

    private func listen(_ name: Notification.Name, object: AnyObject?) {
        let token = NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) {
            [weak self] note in
            #if os(iOS)
            if self?.isStartupNotification(note) == true { return }
            #endif
            self?.send(ToneCommand())
            self?.onStop?(L("音频设备或系统状态变化，已停止测量"))
        }
        tokens.append(token)
    }

    #if os(iOS)
    // iOS can deliver setCategory's notification after start() returns.
    // Accept only the initial transition from no input to our active route.
    private func isStartupNotification(_ note: Notification) -> Bool {
        guard note.name == AVAudioSession.routeChangeNotification,
              let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber,
              reason.uintValue == AVAudioSession.RouteChangeReason.categoryChange.rawValue,
              let previous = note.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription,
              previous.inputs.isEmpty, let startedRoute,
              engine.isRunning, session.category == .playAndRecord,
              session.mode == .measurement, session.sampleRate == rate,
              frequency.withLock({ $0 == 0 }) else { return false }
        let current = session.currentRoute
        guard !current.inputs.isEmpty, current.inputs.map(\.uid) == startedRoute.inputs.map(\.uid),
              current.outputs.map(\.uid) == startedRoute.outputs.map(\.uid) else { return false }
        self.startedRoute = nil
        return true
    }
    #endif

    func stop() {
        send(ToneCommand())
        tokens.forEach(NotificationCenter.default.removeObserver)
        tokens.removeAll()
        #if os(iOS)
        motion.stopDeviceMotionUpdates()
        #endif
        if hasTap { engine.inputNode.removeTap(onBus: 0); hasTap = false }
        engine.stop()
        classifier?.stop()
        #if os(iOS)
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    private final class StreamClock {
        var expected: AVAudioFramePosition?
    }
}
