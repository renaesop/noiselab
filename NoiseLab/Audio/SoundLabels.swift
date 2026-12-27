import AVFoundation
import SoundAnalysis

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

final class SoundLabels: NSObject, SNResultsObserving {
    private var analyzer: SNAudioStreamAnalyzer?
    private let queue = DispatchQueue(label: "NoiseLab.classification", qos: .utility)
    private let capacity = DispatchSemaphore(value: 6)
    private let format: AVAudioFormat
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

    func push(_ samples: [Float], position: AVAudioFramePosition) {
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
        guard let result = result as? SNClassificationResult else { return }
        onLabels?(result.classifications.prefix(3).filter { $0.confidence >= 0.12 }.map {
            SoundLabel($0.identifier, $0.confidence)
        })
    }

    func request(_ request: SNRequest, didFailWithError error: Error) { onLabels?(nil) }
}
