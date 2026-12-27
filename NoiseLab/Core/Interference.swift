import Foundation
import os

struct ToneCommand {
    var hz = 0.0
    var vector = Phasor()
}

/// Each state has its own settling period, longer than one FFT window + typical I/O delay.
/// The acoustic path includes both transducers, buffers and the unknown clock phase.
struct Interference {
    enum Stage: String {
        case idle = "等待实验", baseline = "测量基线", probe = "探测声路", verify = "复核基线"
        case control = "调节相位", recheck = "停声复测", finished = "实验结束"
    }

    static let range = 100.0...450.0
    static let maxGain = 0.015
    static let timeout = 8.0
    private static let probeGain = 0.003
    private(set) var stage = Stage.idle
    private(set) var target = 0.0
    private(set) var elapsed = 0.0
    private(set) var message = ""
    private(set) var baseDB: Double?
    private(set) var changeDB: Double?
    private(set) var command = ToneCommand()
    private(set) var verified = false
    private var baseline = Phasor()
    private var baselinePower = 0.0
    private var recentPowers: [Double] = []
    private var response = Phasor()
    private var path = Phasor()
    private var totalPower = 0.0
    private var stageTime = 0.0
    private var measurements: [Phasor] = []
    private var attempts = 0
    private var rising = 0
    var active: Bool { stage != .idle && stage != .finished }

    mutating func begin(with spectrum: Spectrum) {
        self = Self()
        guard let hz = spectrum.lockedHz, Self.range.contains(hz), !spectrum.clipped else {
            stop(L("需要 100–450 Hz 的稳定主音"))
            return
        }
        target = hz
        totalPower = spectrum.power
        stage = .baseline
        command.hz = hz
    }

    mutating func stop(_ reason: String) {
        // Never present a provisional decrease as a result after interruption.
        if !verified, let changeDB, changeDB < 0 { self.changeDB = nil }
        stage = .finished
        message = reason
        command = ToneCommand()
    }

    mutating func tick(_ amplitude: Phasor, spectrum: Spectrum, dt: Double) {
        guard active else { return }
        elapsed += dt
        stageTime += dt
        if elapsed >= Self.timeout { stop(L("计时结束，已停声")); return }
        if spectrum.clipped || !amplitude.power.isFinite || spectrum.power > 4 * totalPower {
            stop(L("输入过强，已停声"))
            return
        }
        // A hop is half the window. Let the old frame and the acoustic delay
        // clear before measuring. Reserve enough time to listen with output off.
        let settle = max(0.32, 2 * dt + 0.12)
        if stage == .control && elapsed >= Self.timeout - (settle + 5 * dt) {
            command.vector = Phasor()
            stage = .recheck
            measurements.removeAll(keepingCapacity: true)
            stageTime = 0
            return
        }
        guard stageTime >= settle else { return }
        measurements.append(amplitude)
        guard measurements.count == 3 else { return }
        let observed = measurements.reduce(Phasor(), +) * (1.0 / 3)
        // Use the coherent average for phase control only. For level, average
        // powers so a phase change between frames cannot fake cancellation.
        let power = measurements.reduce(0) { $0 + $1.power } / 3
        let spread = measurements.map { ($0 - observed).magnitude }.max() ?? 0
        measurements.removeAll(keepingCapacity: true)
        stageTime = 0
        switch stage {
        case .baseline:
            guard observed.power > 1e-8, spread < 0.12 * observed.magnitude else {
                stop(L("主音不够稳定，请保持声源和手机静止"))
                return
            }
            baseline = observed
            baselinePower = power
            baseDB = decibels(power / 2)
            command.vector = Phasor(x: Self.probeGain)
            stage = .probe
        case .probe:
            response = observed
            command.vector = Phasor()
            stage = .verify
        case .verify:
            guard (observed - baseline).magnitude < baseline.magnitude * 0.20 else {
                stop(L("基线漂移，无法确认干涉效果"))
                return
            }
            let reference = (baseline + observed) * 0.5
            let difference = response - reference
            guard difference.magnitude > 0.04 * reference.magnitude else {
                stop(L("未测到足够的扬声器响应"))
                return
            }
            path = difference * (1 / Self.probeGain)
            command.vector = (observed / path * -0.8).limited(to: Self.maxGain)
            stage = .control
        case .control:
            let change = decibels(power / baselinePower)
            changeDB = change
            rising = change > 0 ? rising + 1 : 0
            attempts += 1
            if change > 2 || rising >= 2 {
                stop(L("目标频率变响，已停声"))
            } else if abs((observed - path * command.vector).magnitude - baseline.magnitude) > 0.25 * baseline.magnitude
                        || spread > 0.25 * baseline.magnitude {
                changeDB = nil
                stop(L("基线漂移，无法确认干涉效果"))
            } else if attempts >= 3 && change > -0.5 {
                stop(L("未观察到持续下降，已停声"))
            } else {
                recentPowers.append(power)
                if recentPowers.count > 3 { recentPowers.removeFirst() }
                let correction = observed / path * 0.65
                command.vector = (command.vector - correction).limited(to: Self.maxGain)
            }
        case .recheck:
            guard recentPowers.count == 3, spread < 0.12 * baseline.magnitude,
                  abs(decibels(power / baselinePower)) <= 1.5 else {
                changeDB = nil
                stop(L("基线漂移，无法确认干涉效果"))
                return
            }
            let residual = recentPowers.reduce(0, +) / Double(recentPowers.count)
            changeDB = decibels(residual / ((baselinePower + power) / 2))
            verified = true
            stop(L("复测完成，已停声"))
        case .idle, .finished: break
        }
    }
}

/// The render callback never waits for the analysis thread. A missed renewal
/// silences output independently of UI updates, input taps and the main queue.
final class ToneRenderer: @unchecked Sendable {
    private struct Request {
        var command = ToneCommand()
        var revision: UInt64 = 0
        var session: UInt64 = 0
    }
    private let request = OSAllocatedUnfairLock(initialState: Request())
    private var revision: UInt64 = 0
    private var session: UInt64 = 0
    private var remaining = 0
    private var lease = 0
    private var phase = 0.0
    private var vector = Phasor()
    private var step = 0.0
    private let rate: Double

    init(rate: Double) { self.rate = rate }
    func submit(_ command: ToneCommand) {
        request.withLock {
            if $0.command.hz == 0 && Interference.range.contains(command.hz) {
                $0.session &+= 1
            }
            $0.command = command
            $0.revision &+= 1
        }
    }
    func render(_ samples: UnsafeMutablePointer<Float>, count: Int) {
        guard let pending = request.withLockIfAvailable({ $0 }) else {
            samples.update(repeating: 0, count: count)
            return
        }
        let command = pending.command
        guard Interference.range.contains(command.hz), command.vector.power.isFinite else {
            samples.update(repeating: 0, count: count)
            vector = Phasor()
            return
        }
        // Count rendered samples independently of the UI timer. Once a lease
        // expires, queued updates cannot restart sound without a stop and rearm.
        if session != pending.session {
            session = pending.session
            remaining = Int(Interference.timeout * rate)
            vector = Phasor()
        }
        if revision != pending.revision {
            revision = pending.revision
            lease = min(remaining, Int(0.4 * rate))
            step = 2 * .pi * command.hz / rate
        }
        let goal = command.vector.limited(to: Interference.maxGain)
        let smoothing = 1 - exp(-1 / (rate * 0.004))
        for i in 0..<count {
            if lease > 0 {
                vector = vector + (goal - vector) * smoothing
                samples[i] = Float(vector.x * cos(phase) - vector.y * sin(phase))
                lease -= 1
                remaining -= 1
                if lease == 0 { remaining = 0 }
            } else {
                samples[i] = 0
                vector = Phasor()
            }
            phase += step
            if phase > 2 * .pi { phase -= 2 * .pi }
        }
    }
}
