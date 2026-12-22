import Foundation

public enum Showcase {
    /// A short performance for the bundled dialogue excerpt. Each character
    /// is a two-frame hold at 24 fps. Other audio uses SpeechTrack.
    private static let drawings: [Mouth] = [
        "ccet aea coa", "ttose att ec", "caaaa aaeta",
        "eeta tacacc", "ctee aaca ca", "aecc cete te", "caaee tcccc"
    ].joined().compactMap {
        switch $0 {
        case "c": return .closed
        case "t": return .teeth
        case "a": return .ah
        case "e": return .ee
        case "s": return .small
        case "o": return .oh
        default: return nil
        }
    }

    public static func dialogue(at t: Double) -> Performance {
        guard t >= 0 && t < Double(drawings.count)/12 else { return Performance() }
        let index = Int(t * 12)
        let shape = drawings[index]
        var result = Performance(.idle, time: t, mouth: shape, emphasis: shape == .ah ? 0.65 : 0)
        result.gaze = CGPoint(x:0, y: (19...37).contains(index) ? 0.85 : -0.1)
        return result
    }

    public static let beats: [(Expression, TimeInterval)] = [
        (.idle, 1), (.listening, 1.6), (.thinking, 3.2), (.surprised, 0.85),
        (.wink, 1.15), (.bashful, 1.8), (.worried, 1.25), (.determined, 1),
        (.glitch, 1.4), (.unimpressed, 1.2), (.pixelSnack, 4.5),
        (.laugh, 1.5), (.happy, 1), (.sleepy, 3.5)
    ]
    public static let duration = beats.reduce(0) { $0 + $1.1 }

    public static func frame(at time: Double) -> Performance {
        var t = time.truncatingRemainder(dividingBy: duration)
        for (expression, length) in beats {
            if t < length { return Performance(expression, time:t) }
            t -= length
        }
        return Performance()
    }
}
