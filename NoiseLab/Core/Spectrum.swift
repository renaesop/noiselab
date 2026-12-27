import Accelerate
import Foundation

func decibels(_ power: Double) -> Double { 10 * log10(max(1e-12, power)) }

struct Phasor {
    var x = 0.0
    var y = 0.0
    var power: Double { x * x + y * y }
    var magnitude: Double { sqrt(power) }
    var angle: Double { atan2(y, x) }

    static func + (a: Self, b: Self) -> Self { Self(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: Self, b: Self) -> Self { Self(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: Self, b: Double) -> Self { Self(x: a.x * b, y: a.y * b) }
    static func * (a: Self, b: Self) -> Self {
        Self(x: a.x * b.x - a.y * b.y, y: a.x * b.y + a.y * b.x)
    }
    static func / (a: Self, b: Self) -> Self {
        a * Self(x: b.x, y: -b.y) * (1 / max(1e-18, b.power))
    }
    func limited(to cap: Double) -> Self { self * min(1, cap / max(magnitude, 1e-12)) }
}

struct Spectrum {
    static let bandCount = 84
    static let low = 20.0
    static let high = 20_000.0
    static func frequency(at fraction: Double) -> Double { low * pow(high / low, fraction) }

    var power = 0.0
    var weightedPower = 0.0
    var peak = 0.0
    var dominant = 0.0
    var lockedHz: Double?
    var toneFraction = 0.0
    var fractions = [0.0, 0.0, 0.0]
    var bars = Array(repeating: -120.0, count: bandCount)
    var clipped: Bool { peak >= 0.999 }
    var character: String {
        if power < 1e-10 { return L("接近静音") }
        if clipped { return L("输入削波") }
        if toneFraction > 0.4 { return L("窄带音调") }
        if fractions[0] > 0.55 { return L("低频为主") }
        if fractions[2] > 0.6 { return L("高频为主") }
        return L("混合频谱")
    }
}

/// Uses the phase advance of the *same* FFT bin across overlapping frames.
/// Rejects wandering peaks, transients and low-SNR tones before arming the lab.
private struct ToneTracker {
    private var frequencies: [Double] = []
    private var previous: (bin: Int, phase: Double)?
    mutating func track(bin: Int, phase: Double, width: Double, eligible: Bool) -> Double? {
        defer { previous = (bin, phase) }
        guard eligible, let last = previous, last.bin == bin else {
            frequencies = []
            return nil
        }
        let delta = phase - last.phase - Double(bin) * .pi
        let frequency = (Double(bin) + atan2(sin(delta), cos(delta)) / .pi) * width
        if let first = frequencies.first, abs(first - frequency) > 0.45 { frequencies = [] }
        frequencies.append(frequency)
        if frequencies.count > 14 { frequencies.removeFirst() }
        guard frequencies.count == 14 else { return nil }
        let mean = frequencies.reduce(0, +) / Double(frequencies.count)
        let variance = frequencies.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / 14
        return variance < 0.015 ? mean : nil
    }
}

/// One instance per input stream, confined to the analysis queue.
final class SpectrumAnalyzer {
    static let count = 8192
    static let hop = count / 2
    let rate: Double
    var interval: Double { Double(Self.hop) / rate }
    private let fft: FFTSetupD
    private let window: [Double]
    private let weights: [Double]
    private let barIndices: [Int]
    private let scale: Double
    private var samples = [Double](repeating: 0, count: count)
    private var real = [Double](repeating: 0, count: count)
    private var imag = [Double](repeating: 0, count: count)
    private var powers = [Double](repeating: 0, count: count / 2)
    private var tracker = ToneTracker()
    private var filled = 0
    private var frameStart = 0
    private var pendingPeak = 0.0

    init(rate: Double) {
        self.rate = rate
        let n = Self.count
        fft = vDSP_create_fftsetupD(13, FFTRadix(kFFTRadix2))!
        let hann = (0..<n).map { 0.5 - 0.5 * cos(2 * .pi * Double($0) / Double(n)) }
        window = hann
        scale = 2 / (Double(n) * hann.reduce(0) { $0 + $1 * $1 })
        let binWidth = rate / Double(n)
        weights = (0..<n/2).map { Self.aWeight(Double($0) * binWidth) }
        barIndices = (0..<n/2).map {
            let f = max(Spectrum.low, Double($0) * binWidth)
            return min(Spectrum.bandCount - 1, Int(log10(f / Spectrum.low) / 3 * Double(Spectrum.bandCount)))
        }
    }
    deinit { vDSP_destroy_fftsetupD(fft) }

    // Frequency-domain approximation, power ratio normalized near 1 kHz.
    static func aWeight(_ f: Double) -> Double {
        let t = f * f
        let high = 12194.0 * 12194.0
        let numerator = high * t * t
        let cross = sqrt((t + 107.7 * 107.7) * (t + 737.9 * 737.9))
        let response = numerator / ((t + 20.6 * 20.6) * cross * (t + high))
        return response * response * pow(10, 0.2)
    }

    func consume(_ input: [Float], frame: (Spectrum) -> Void) {
        for value in input {
            let sample = value.isFinite ? Double(value) : 0
            pendingPeak = max(pendingPeak, abs(sample))
            samples[filled] = sample
            filled += 1
            if filled == Self.count {
                frame(analyze())
                samples.withUnsafeMutableBufferPointer { b in
                    b.baseAddress!.update(from: b.baseAddress! + Self.hop, count: Self.hop)
                }
                filled = Self.hop
                frameStart += Self.hop
                pendingPeak = 0
            }
        }
    }

    /// Complex amplitude at a fixed frequency, relative to sample zero, not this window.
    func amplitude(at frequency: Double) -> Phasor {
        let step = -2 * .pi * frequency / rate
        let initial = step * Double(frameStart)
        let delta = Phasor(x: cos(step), y: sin(step))
        var oscillator = Phasor(x: cos(initial), y: sin(initial))
        var sum = Phasor()
        for i in samples.indices {
            sum = sum + oscillator * (samples[i] * window[i])
            oscillator = oscillator * delta
        }
        return sum * (4 / Double(Self.count))
    }

    private func analyze() -> Spectrum {
        let n = Self.count
        vDSP_vmulD(samples, 1, window, 1, &real, 1, vDSP_Length(n))
        vDSP_vclrD(&imag, 1, vDSP_Length(n))
        real.withUnsafeMutableBufferPointer { r in
            imag.withUnsafeMutableBufferPointer { i in
                var split = DSPDoubleSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                vDSP_fft_zipD(fft, &split, 1, 13, FFTDirection(FFT_FORWARD))
                vDSP_zvmagsD(&split, 1, &powers, 1, vDSP_Length(n / 2))
            }
        }
        var result = Spectrum()
        result.peak = pendingPeak
        let width = rate / Double(n)
        let first = max(1, Int(ceil(Spectrum.low / width)))
        let end = min(n / 2 - 1, Int(Spectrum.high / width))
        var bars = [Double](repeating: 0, count: Spectrum.bandCount)
        var top = first
        for i in first...end {
            let power = powers[i] * scale
            let hz = Double(i) * width
            result.power += power
            result.weightedPower += power * weights[i]
            result.fractions[hz < 250 ? 0 : (hz < 2000 ? 1 : 2)] += power
            bars[barIndices[i]] += power
            if powers[i] > powers[top] { top = i }
        }
        result.bars = bars.map(decibels)
        if result.power > 1e-12 {
            result.fractions = result.fractions.map { $0 / result.power }
            let left = log(max(powers[top - 1], 1e-24))
            let center = log(max(powers[top], 1e-24))
            let right = log(max(powers[min(top + 1, powers.count - 1)], 1e-24))
            let offset = 0.5 * (left - right) / min(-1e-15, left - 2 * center + right)
            result.dominant = (Double(top) + max(-0.5, min(0.5, offset))) * width
            let neighborhood = powers[max(first, top - 1)...min(end, top + 1)]
            result.toneFraction = min(1, neighborhood.reduce(0, +) * scale / result.power)
        }
        let phase = atan2(imag[top], real[top])
        result.lockedHz = tracker.track(bin: top, phase: phase, width: width,
            eligible: result.toneFraction > 0.45 && result.power > 1e-8 && !result.clipped)
        return result
    }
}
