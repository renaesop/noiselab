import Foundation

/// Synthetic input only. Nothing from this model reaches an audio device.
/// The virtual room mixes the test tone, its harmonics, broadband noise and
/// a speaker with an unknown acoustic gain and delay at the test frequency.
struct Simulation {
    static let rate = 48_000.0
    static let tone = 180.0
    var room = Phasor(x: -0.72, y: 0.92)
    var frequency = tone
    private var index = 0
    private var seed: UInt64 = 42
    private var pink = 0.0
    private var phase = 0.0

    mutating func chunk(_ command: ToneCommand = ToneCommand(), count: Int = SpectrumAnalyzer.hop) -> [Float] {
        let reflected = command.vector * room
        var output = [Float](repeating: 0, count: count)
        for i in output.indices {
            let t = Double(index) / Self.rate
            let theta = 2 * Double.pi * frequency * t
            seed = seed &* 6364136223846793005 &+ 1
            let noise = Double(seed >> 32) / Double(UInt32.max) * 2 - 1
            pink = 0.94 * pink + 0.06 * noise
            let voice = 0.0018 * sin(theta * 2) + 0.0009 * sin(theta * 4)
            let bed = 0.0026 * noise + 0.008 * pink
            let source = 0.009 * cos(theta + 0.5) + voice + bed
            let reflection = reflected.x * cos(phase) - reflected.y * sin(phase)
            output[i] = Float(source + reflection)
            index += 1
            phase += 2 * .pi * command.hz / Self.rate
            if phase > 2 * .pi { phase -= 2 * .pi }
        }
        return output
    }
}
