import AVFoundation
import SoundAnalysis
import os

struct SoundLabel: Equatable, Identifiable {
    let id: String
    let name: String
    let confidence: Double

    init(_ identifier: String, _ confidence: Double, bundle: Bundle = .main) {
        id = identifier
        self.confidence = confidence
        let other = bundle.localizedString(forKey: "unknown", value: "Other sound", table: "SoundSources")
        name = bundle.localizedString(forKey: identifier, value: other, table: "SoundSources")
    }
}

/// Classification windows overlap. An observation delivered after the speaker
/// stops can still contain its probe. Compare against the *start* of the window
/// on the input sample clock, not the time the callback reaches the UI.
enum ClassificationWindow {
    case measuring, experiment, awaitingInput, after(Double)

    mutating func setExperimentActive(_ active: Bool) {
        if active { self = .experiment }
        else if case .experiment = self { self = .awaitingInput }
    }

    mutating func receivedBuffer(endingAt end: Double) {
        if case .awaitingInput = self { self = .after(end + 0.5) }
    }

    func accepts(start: Double) -> Bool {
        guard start.isFinite else { return false }
        switch self {
        case .measuring: return true
        case .experiment, .awaitingInput: return false
        case .after(let boundary): return start >= boundary
        }
    }
}

final class SoundLabels: NSObject, SNResultsObserving {
    private var analyzer: SNAudioStreamAnalyzer?
    private let queue = DispatchQueue(label: "NoiseLab.classification", qos: .utility)
    private let capacity = DispatchSemaphore(value: 6)
    private let format: AVAudioFormat
    private let window = OSAllocatedUnfairLock(initialState: ClassificationWindow.measuring)
    var onLabels: (([SoundLabel]?) -> Void)?

    init(format: AVAudioFormat) {
        self.format = format
        super.init()
    }

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            do {
                let stream = SNAudioStreamAnalyzer(format: self.format)
                let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
                try stream.add(request, withObserver: self)
                self.analyzer = stream
            } catch { self.onLabels?(nil) }
        }
    }

    func setExperimentActive(_ active: Bool) {
        window.withLock { $0.setExperimentActive(active) }
    }

    func push(_ samples: [Float], position: AVAudioFramePosition) {
        let end = (Double(position) + Double(samples.count)) / format.sampleRate
        window.withLock { $0.receivedBuffer(endingAt: end) }
        guard capacity.wait(timeout: .now()) == .success else { return }
        queue.async { [weak self] in
            guard let self else { return }
            defer { self.capacity.signal() }
            guard let analyzer = self.analyzer,
                  let pcm = AVAudioPCMBuffer(pcmFormat: self.format, frameCapacity: AVAudioFrameCount(samples.count)),
                  let data = pcm.floatChannelData?[0] else { return }
            pcm.frameLength = pcm.frameCapacity
            data.update(from: samples, count: samples.count)
            analyzer.analyze(pcm, atAudioFramePosition: position)
        }
    }

    func stop() {
        queue.async { [self] in
            analyzer?.removeAllRequests()
            analyzer = nil
        }
    }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult,
              window.withLock({ $0.accepts(start: result.timeRange.start.seconds) }) else { return }
        onLabels?(result.classifications.prefix(3).filter { $0.confidence >= 0.12 }.map {
            SoundLabel($0.identifier, $0.confidence)
        })
    }

    func request(_ request: SNRequest, didFailWithError error: Error) { onLabels?(nil) }
}
