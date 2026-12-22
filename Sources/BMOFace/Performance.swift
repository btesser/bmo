import Foundation

public enum Expression: String, CaseIterable, Sendable {
    case idle, listening, thinking, happy, bashful, surprised, worried, determined
    case unimpressed, sleepy, wink, laugh, pixelSnack, glitch
}

public enum Mouth: String, CaseIterable, Sendable {
    case closed, teeth, small, ee, ah, oh, oo, wide
}

/// Sample with a monotonic clock in seconds. The optional mouth overrides the
/// expression's own mouth, so speech and facial acting can be controlled independently.
public struct Performance: Sendable {
    public var expression: Expression
    public var time: Double
    public var mouth: Mouth?
    public var emphasis: Double
    public var gaze: CGPoint?

    public init(_ expression: Expression = .idle, time: Double = 0, mouth: Mouth? = nil,
                emphasis: Double = 0, gaze: CGPoint? = nil) {
        self.expression = expression
        self.time = time.isFinite ? max(0, time) : 0
        self.mouth = mouth
        self.emphasis = min(1, max(0, emphasis))
        self.gaze = gaze
    }
}

enum Eyes { case dots, happy, shut, bars, half, pinch, wink }
enum Brows { case none, up, puzzled, sad, stern, flat }

struct Pose: Equatable {
    var eyes = Eyes.dots
    var brows = Brows.none
    var mouth = Mouth.closed
    var width = 162.0, curve = 34.0
    var dx = 0.0, dy = 0.0, tilt = 0.0
    var eyeWidth = 42.0, eyeHeight = 65.0
    var mouthX = 0.0, mouthY = 0.0
    var blush = 0.0
    var pixel: CGPoint?
    var chewing = false
    var surprise = false
    var dim = 0.0
    var glitch = false
    var worried = false

    // Draw on twos at 24 fps. Leave the eyes still between deliberate glances.
    init(_ input: Performance) {
        let t = floor(input.time * 12) / 12
        let beat = t.truncatingRemainder(dividingBy: 23)
        let blink = [2.83, 6.25, 6.58, 11.25, 16.08, 19.75, 22.33]
            .contains { beat >= $0 && beat < $0 + 0.15 }
        var canBlink = true
        switch input.expression {
        case .idle:
            if (4.0..<5.25).contains(beat) { dx = -33; dy = -9 }
            if (13.0..<14.83).contains(beat) { dx = 30; dy = 12 }
            if (17.5..<18.5).contains(beat) { eyes = .happy; curve = 52 }
        case .listening:
            brows = .up; dy = -20; eyeHeight = 73; width = 120; curve = 14
            let u = t.truncatingRemainder(dividingBy: 4.5)
            if u < 0.34 { dy += 24 * sin(u * 9.24) }
            if u > 3 { tilt = -0.05; brows = .puzzled }
        case .thinking:
            let u = t.truncatingRemainder(dividingBy: 5)
            dx = u < 2.5 ? 38 : -38; dy = -34
            brows = .puzzled; width = 82; curve = -5; mouthX = -dx * 1.6
            if u > 4.1 { eyes = .shut; mouth = .oo; dx = 0; mouthX = 0 }
        case .happy:
            eyes = .happy; curve = 65; width = 198; dy = -8
        case .bashful:
            blush = min(1,t * 2.4); dy = 22; curve = 39
            if t > 0.33 { dx = -24; tilt = -0.042 }
            if t.truncatingRemainder(dividingBy: 4) > 2.5 { eyes = .shut }
        case .surprised:
            brows = .up; mouth = .oh; dy = -22; eyeHeight = 88; eyeWidth = 39
            surprise = true
            if t < 0.25 { mouth = .wide; eyeHeight = 103 }
        case .worried:
            brows = .sad; width = 128; curve = -39; worried = true; dy = 16
            if t.truncatingRemainder(dividingBy: 4) > 3.16 { dx = -25 }
        case .determined:
            brows = .stern; width = 136; curve = -19; eyeHeight = 51; dy = 15
        case .unimpressed:
            eyes = .bars; width = 110; curve = 0; dy = 15
            if t.truncatingRemainder(dividingBy: 5) > 3.8 { eyes = .half; brows = .flat }
        case .sleepy:
            eyes = .shut; dim = min(1, t * 0.65)
            let breath = sin(t * 1.65)
            dy = 23 + 10 * breath; curve = 17; width = 100
            if breath > 0.63 { mouth = .oo }
        case .wink:
            let u = t.truncatingRemainder(dividingBy: 2.6)
            if u < 0.84 { eyes = .wink; tilt = -0.065; mouth = .teeth }
            canBlink = false
        case .laugh:
            let u = t.truncatingRemainder(dividingBy: 1.5)
            eyes = .happy; mouth = u > 1.17 ? .teeth : (u < 0.5 || u > 0.83 ? .wide : .ah)
            dy = -18 * abs(sin(6.28 * u)); width = 238
        case .pixelSnack:
            // A pixel ricochets off both eyes, drops into the mouth, then gets chewed.
            let u = t.truncatingRemainder(dividingBy: 4.5)
            canBlink = false
            if u < 2.25 {
                let i = Int(u / 0.75), p = u / 0.75 - Double(i)
                let xs = [-348.0, -202, 202, 0], ys = [-262.0, -109, -109, 75]
                let x = xs[i] + (xs[i+1] - xs[i]) * p
                let y = ys[i] + (ys[i+1] - ys[i]) * p - (i == 0 ? 0 : 440*p*(1-p))
                pixel = CGPoint(x:x,y:y)
                mouthX = x * 0.15; mouth = u > 1.83 ? .ah : .oo
                if i > 0 && p < 0.16 { eyes = .pinch }
            } else if u < 3.25 {
                eyes = .shut; chewing = true; width = 65; curve = 5
                mouthX = Int(u*6).isMultiple(of: 2) ? -20 : 20
            } else { eyes = .happy; blush = 0.65; curve = 55 }
        case .glitch:
            let u = t.truncatingRemainder(dividingBy: 3)
            glitch = u < 0.42 || (1.0..<1.25).contains(u)
            eyes = glitch ? .bars : .half; width = 133; curve = -8
            if glitch { dx = sin(t*29)*22; mouth = .small }
        }
        if let gaze = input.gaze, input.expression == .idle || input.expression == .listening {
            dx = min(1,max(-1,gaze.x))*52; dy += min(1,max(-1,gaze.y))*34
        }
        if canBlink && blink && eyes == .dots { eyes = .shut }
        if let override = input.mouth {
            mouth = override; chewing = false; pixel = nil
            dy -= input.emphasis * 13
            if input.emphasis > 0.86 && brows == .none && eyes == .dots { brows = .up }
        }
    }
}
