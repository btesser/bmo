import AppKit
import CoreText

struct WorkDisplay {
    enum Pattern: CaseIterable {
        case wave, comet, bounce, equalizer, scan, helix, rain, battery, orbit, sparkle

        func draw(in c: CGContext, time: Double) {
            let t = floor(time * 12) / 12
            c.saveGState()
            defer { c.restoreGState() }
            c.setFillColor(CGColor(red:0.02, green:0.12, blue:0.09, alpha:1))
            func block(_ x: Double, _ y: Double, _ alpha: Double = 1, _ w: Double = 1, _ h: Double = 1) {
                c.setAlpha(alpha)
                c.fill(CGRect(x:x.rounded()*7, y:y.rounded()*7, width:w*7, height:h*7))
            }
            switch self {
            case .wave:
                for i in -5...5 {
                    let x = Double(i)
                    block(x*3-1, 2*sin(t*5-x)-1, 0.85, 2, 2)
                }
            case .comet:
                for i in 0..<10 {
                    let a = t*4-Double(i)*0.3
                    block(11*cos(a), 3*sin(a), 1-Double(i)*0.09)
                }
            case .bounce:
                let x = 14*sin(t*2)
                block(x-1, 2-5*abs(cos(t*4)), 1, 2, 2)
                block(x-4, 5, 0.5, 8)
            case .equalizer:
                for i in -4...4 {
                    let x = Double(i), height = 4 + round(3*sin(t*(5+x/2)+x*x))
                    block(x*3-1, 4-height, 0.8, 2, height)
                }
            case .scan:
                for i in -8...8 {
                    let x = Double(i)
                    block(x*2, -2, max(0.13, 1-abs(x-8*sin(t*3))/4), 1, 4)
                }
            case .helix:
                for i in -8...8 {
                    let x = Double(i), y = 3*sin(x*0.6+t*4)
                    block(x*2, y)
                    block(x*2, -y, 0.4)
                }
            case .rain:
                for i in -5...5 {
                    let x = Double(i)
                    let y = (t*(8+abs(x))+x*x*3+20+x).truncatingRemainder(dividingBy:10)-5
                    block(x*3, y)
                    block(x*3, y-1, 0.35)
                }
            case .battery:
                for y in [-4.0, 3.0] { block(-12, y, 0.8, 24) }
                block(-12,-3,0.8,1,6)
                block(11,-3,0.8,1,6)
                block(12,-2,0.8,2,4)
                for i in 0..<(Int(t*5)%8) { block(Double(i*3-10),-2,1,2,4) }
            case .orbit:
                block(-1,-1,1,2,2)
                for i in 0..<3 {
                    let a = t*3+Double(i)*2*Double.pi/3
                    block(12*cos(a),4*sin(a),0.75)
                }
            case .sparkle:
                for i in -2...2 {
                    let x = Double(i)*7, y = Double(i%2)*2
                    let r = round(1+sin(t*5+Double(i)*2.5))
                    block(x-r,y,0.9,2*r+1)
                    block(x,y-r,0.9,1,2*r+1)
                }
            }
        }
    }

    private var deck = [Pattern]()
    private(set) var pattern: Pattern?
    private var nextChange = 0.0
    private var started = 0.0
    private var entries = [String]()
    private var replyRows = [String]()
    var playbackFraction = 0.0
    private var cachedLines = [String]()
    private var bitmap: CGImage?

    mutating func begin(at time: Double) {
        started = time
        nextChange = time
        clear()
        advance(at:time)
    }

    mutating func advance(at time: Double) {
        guard time >= nextChange else { return }
        if deck.isEmpty {
            deck = Pattern.allCases.shuffled()
            if deck.last == pattern { deck.swapAt(0, deck.count-1) }
        }
        pattern = deck.removeLast()
        nextChange = time + 4
    }

    mutating func log(_ text: String) {
        entries.append(String(text.prefix(2000)))
        entries = Array(entries.suffix(10))
    }

    mutating func reply(_ text: String) {
        replyRows = Self.wrap("BMO> " + text)
    }

    mutating func clear() {
        replyRows = []
        playbackFraction = 0
        entries = []
        cachedLines = []
        bitmap = nil
    }

    static func wrap(_ text: String) -> [String] {
        var rows = [String]()
        var line = ""
        for word in text.split(whereSeparator: { $0.isWhitespace }) {
            if !line.isEmpty && line.count + word.count + 1 > 36 {
                rows.append(line)
                line = ""
            }
            var rest = word
            while rest.count > 36 {
                rows.append(String(rest.prefix(36)))
                rest = rest.dropFirst(36)
            }
            line += (line.isEmpty ? "" : " ") + rest
        }
        if !line.isEmpty { rows.append(line) }
        return rows
    }

    // Rasterize at terminal resolution, then enlarge whole pixels even on Retina.
    private mutating func console(seconds: Int) -> CGImage? {
        var lines = entries.flatMap(Self.wrap)
        if !replyRows.isEmpty {
            let position = Int(playbackFraction * Double(replyRows.count))
            let start = min(max(0,position-2), max(0,replyRows.count-7))
            let status = lines.popLast() ?? ""
            lines += replyRows.dropFirst(start).prefix(7)
            lines.append(status)
        }
        let rows = ["BMO // " + String(format:"%02d:%02d",seconds/60,seconds%60)] +
            lines.suffix(8)
        if rows == cachedLines { return bitmap }
        guard let ctx = CGContext(data:nil,width:296,height:180,bitsPerComponent:8,bytesPerRow:0,
                                  space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.setShouldAntialias(false)
        ctx.setShouldSubpixelPositionFonts(false)
        let font = NSFont(name:"Menlo-Bold",size:13) ?? .monospacedSystemFont(ofSize:13,weight:.bold)
        for (i,row) in rows.enumerated() {
            let line = NSAttributedString(string:row,attributes:[.font:font,.foregroundColor:NSColor.black])
            ctx.textPosition = CGPoint(x:0,y:165-i*18)
            CTLineDraw(CTLineCreateWithAttributedString(line),ctx)
        }
        cachedLines = rows
        bitmap = ctx.makeImage()
        return bitmap
    }

    mutating func draw(in c: CGContext, bounds: CGRect, time: Double, advanced: Bool, working: Bool) {
        c.saveGState()
        defer { c.restoreGState() }
        let scale = min(bounds.width/800,bounds.height/600)
        let elapsed = max(0,time-started)
        if advanced {
            c.setFillColor(CGColor(red:0.8,green:1,blue:0.858,alpha:0.76))
            c.fill(bounds)
            if let image = console(seconds:Int(elapsed)) {
                c.saveGState()
                c.translateBy(x:bounds.midX,y:bounds.midY-24*scale)
                c.scaleBy(x:scale,y:-scale)
                c.interpolationQuality = .none
                c.setAlpha(0.86)
                c.draw(image,in:CGRect(x:-370,y:-225,width:740,height:450))
                c.restoreGState()
            }
        }
        if working {
            c.translateBy(x:bounds.midX,y:bounds.midY+214*scale)
            c.scaleBy(x:scale,y:scale)
            pattern?.draw(in:c,time:elapsed)
        }
    }
}
