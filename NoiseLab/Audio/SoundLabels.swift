import AVFoundation
import SoundAnalysis

struct SoundLabel: Equatable {
    let name: String
    let confidence: Double

    init(_ identifier: String, _ confidence: Double) {
        self.confidence = confidence
        name = Self.names[identifier] ?? identifier.replacingOccurrences(of: "_", with: " ")
    }

    private static let names = [
        "speech": L("说话声"), "conversation": L("交谈声"), "shout": L("喊声"),
        "laughter": L("笑声"), "baby_crying": L("婴儿哭声"), "music": L("音乐"), "singing": L("歌声"),
        "silence": L("安静"), "environmental_noise": L("环境底噪"), "white_noise": L("白噪声"),
        "traffic": L("道路交通"), "traffic_noise": L("车流声"), "vehicle": L("车辆"), "car": L("汽车"),
        "motorcycle": L("摩托车"), "car_horn": L("汽车鸣笛"), "airplane": L("飞机"), "train": L("火车"),
        "engine": L("发动机"), "engine_idling": L("发动机怠速"), "siren": L("警笛"), "alarm": L("警报"),
        "mechanical_fan": L("风扇"), "air_conditioner": L("空调"), "vacuum_cleaner": L("吸尘器"),
        "wind": L("风声"), "wind_noise": L("风噪"), "rain": L("雨声"), "water": L("水声"), "thunder": L("雷声"),
        "bird": L("鸟鸣"), "dog": L("狗叫"), "dog_bark": L("犬吠"), "cat": L("猫叫"),
        "footsteps": L("脚步声"), "typing": L("打字声"), "keyboard_typing": L("键盘声"),
        "door_slam": L("关门声"), "knock": L("敲击声"), "drill": L("电钻"), "hammer": L("锤击声")
    ]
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
