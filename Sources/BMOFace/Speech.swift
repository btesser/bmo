import AVFoundation

public struct SpeechCue: Sendable, Equatable {
    public let mouth: Mouth
    public let emphasis: Double
    public static let pause = SpeechCue(mouth: .closed, emphasis: 0)

    public init(mouth: Mouth, emphasis: Double) {
        self.mouth = mouth
        self.emphasis = min(1, max(0, emphasis))
    }
}

/// Acoustic fallback for voice models without phoneme timing. Read cues against
/// the audio playback clock, so dropped view frames never accumulate drift.
public struct SpeechTrack: Sendable {
    public static let fps = 12.0
    public let cues: [SpeechCue]
    public let duration: TimeInterval

    public func cue(at time: TimeInterval) -> SpeechCue {
        guard time >= 0, time < duration else { return .pause }
        let index = Int(time * Self.fps)
        return cues.indices.contains(index) ? cues[index] : .pause
    }

    public init(url: URL) throws {
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        let rate = format.sampleRate
        let step = rate / Self.fps
        guard rate >= 8000, file.length > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(ceil(step))) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var frames = [Features]()
        var count = 0
        while file.framePosition < file.length {
            if Task.isCancelled { throw CancellationError() }
            let next = Int((Double(frames.count+1) * step).rounded())
            let wanted = min(Int(buffer.frameCapacity), next - count)
            try file.read(into: buffer, frameCount: AVAudioFrameCount(wanted))
            let n = Int(buffer.frameLength)
            guard n > 0, let samples = buffer.floatChannelData else { break }
            var mono = [Float](repeating: 0, count: n)
            for channel in 0..<Int(format.channelCount) {
                for j in 0..<n { mono[j] += samples[channel][j] / Float(format.channelCount) }
            }
            frames.append(Features(mono, sampleRate: rate))
            count += n
        }
        guard count > 0 else { throw CocoaError(.fileReadCorruptFile) }
        duration = Double(count) / rate
        let levels = frames.map(\.rms).sorted()
        let reference = max(0.003, levels[Int(Double(levels.count-1)*0.95)])
        cues = frames.map { $0.cue(reference: reference) }
    }

    /// For a live stream, pass consecutive ~83 ms mono chunks and a typical
    /// loud vowel RMS for that voice. Schedule the cue when that chunk plays.
    public static func analyze(_ samples: [Float], sampleRate: Double,
                               referenceRMS: Double = 0.16) -> SpeechCue {
        guard sampleRate.isFinite, sampleRate >= 8000, !samples.isEmpty else { return .pause }
        return Features(samples, sampleRate: sampleRate).cue(reference: max(0.003, referenceRMS))
    }
}

private struct Features {
    let rms: Double
    var low = 0.0, middle = 0.0, high = 0.0, hiss = 0.0

    init(_ samples: [Float], sampleRate: Double) {
        let energy = samples.reduce(0.0) { $0 + Double($1)*Double($1) }
        rms = sqrt(energy / Double(samples.count))
        guard rms > 0.0004 else { return }
        // Compare broad formant regions using short Goertzel windows. A single
        // full-frame spectrum would miss harmonics between frequency bins.
        let span = max(1, Int(sampleRate * 0.010))
        for hz in stride(from: 200, through: min(6200, Int(sampleRate/2)-1), by: 100) {
            let k = 2 * cos(2 * .pi * Double(hz) / sampleRate)
            var power = 0.0, a = 0.0, b = 0.0
            for (i, sample) in samples.enumerated() {
                let value = Double(sample) + k*a - b
                b = a; a = value
                if (i+1).isMultiple(of: span) || i == samples.count-1 {
                    power += a*a + b*b - k*a*b
                    a = 0; b = 0
                }
            }
            switch hz {
            case ...500: low += power
            case ...1400: middle += power
            case ...3000: high += power
            default: hiss += power
            }
        }
    }

    func cue(reference: Double) -> SpeechCue {
        let level = rms / reference
        guard level > 0.044, rms > 0.0004 else { return .pause }
        let mouth: Mouth
        if hiss > (low + middle + high)*0.42 { mouth = .teeth }
        else if level < 0.16 { mouth = .small }
        else if low > 4.5*middle && high < 0.035*low && level < 0.88 { mouth = level < 0.43 ? .oo : .oh }
        else if high > middle*0.78 { mouth = .ee }
        else if level > 1.04 { mouth = .wide }
        else if level > 0.47 { mouth = .ah }
        else { mouth = .ee }
        return SpeechCue(mouth: mouth, emphasis: level)
    }
}
