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
        "speech": "说话声", "conversation": "交谈声", "shout": "喊声",
        "laughter": "笑声", "baby_crying": "婴儿哭声", "music": "音乐", "singing": "歌声",
        "silence": "安静", "environmental_noise": "环境底噪", "white_noise": "白噪声",
        "traffic": "道路交通", "traffic_noise": "车流声", "vehicle": "车辆", "car": "汽车",
        "motorcycle": "摩托车", "car_horn": "汽车鸣笛", "airplane": "飞机", "train": "火车",
        "engine": "发动机", "engine_idling": "发动机怠速", "siren": "警笛", "alarm": "警报",
        "mechanical_fan": "风扇", "air_conditioner": "空调", "vacuum_cleaner": "吸尘器",
        "wind": "风声", "wind_noise": "风噪", "rain": "雨声", "water": "水声", "thunder": "雷声",
        "bird": "鸟鸣", "dog": "狗叫", "dog_bark": "犬吠", "cat": "猫叫",
        "footsteps": "脚步声", "typing": "打字声", "keyboard_typing": "键盘声",
        "door_slam": "关门声", "knock": "敲击声", "drill": "电钻", "hammer": "锤击声"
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
