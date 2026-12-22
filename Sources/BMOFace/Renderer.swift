import CoreGraphics
import Foundation

/// Pass a flipped (top-left origin) context. The mint field bleeds to every edge.
public enum FaceRenderer {
    public static func draw(_ frame: Performance, in context: CGContext, size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let p = Pose(frame)
        context.saveGState()
        defer { context.restoreGState() }
        let c = context
        c.setFillColor(CGColor(srgbRed: 0.80 - 0.28*p.dim, green: 1 - 0.27*p.dim,
                               blue: 0.858 - 0.20*p.dim, alpha: 1))
        c.fill(CGRect(origin: .zero, size: size))
        c.translateBy(x: size.width/2, y: size.height/2)
        let scale = min(size.width/800, size.height/600)
        c.scaleBy(x: scale, y: scale)
        c.translateBy(x: p.dx, y: p.dy)
        c.rotate(by: p.tilt)
        c.setLineCap(.round); c.setLineJoin(.round)
        let pen = Pen(c: c)
        if p.glitch {
            // Displace bands of the actual drawing, keeping the rest of the field intact.
            for i in -12...12 {
                c.saveGState()
                c.clip(to: CGRect(x: -400, y: i*20, width: 800, height: 20))
                c.translateBy(x: 35*sin(Double(i)*8 + floor(frame.time*12)), y: 0)
                pen.paint(p)
                c.restoreGState()
            }
        } else { pen.paint(p) }
    }
}

private struct Pen {
    let c: CGContext
    let ink = CGColor(srgbRed: 0.019, green: 0.029, blue: 0.024, alpha: 1)
    let inside = CGColor(srgbRed: 0.114, green: 0.49, blue: 0.203, alpha: 1)
    let tongue = CGColor(srgbRed: 0.35, green: 0.866, blue: 0.43, alpha: 1)
    let white = CGColor(srgbRed: 1, green: 1, blue: 0.983, alpha: 1)

    func arc(_ x: Double, _ y: Double, _ w: Double, _ bend: Double,
             _ weight: Double = 4, slope: Double = 0) {
        c.beginPath()
        c.move(to: CGPoint(x: x-w/2, y: y-slope/2))
        c.addQuadCurve(to: CGPoint(x: x+w/2, y: y+slope/2), control: CGPoint(x:x, y:y+bend))
        c.setStrokeColor(ink); c.setLineWidth(weight); c.strokePath()
    }

    func oval(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: CGColor) {
        c.setFillColor(color)
        c.fillEllipse(in: CGRect(x: x-w/2, y: y-h/2, width: w, height: h))
    }

    func paint(_ p: Pose) {
        for side in [-1.0, 1.0] {
            c.saveGState()
            c.translateBy(x: side*202, y: -94)
            c.scaleBy(x: side, y: 1)
            if p.blush > 0 {
                c.saveGState()
                c.translateBy(x: 24, y: 106)
                c.scaleBy(x: 1, y: 0.63)
                let pink = CGColor(srgbRed: 1, green: 0.35, blue: 0.52, alpha: 0.67*p.blush)
                let colors = [pink, pink, pink.copy(alpha: 0)!] as CFArray
                let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                          colors: colors, locations: [0,0.58,1])!
                c.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0,
                                     endCenter: .zero, endRadius: 74, options: [])
                c.restoreGState()
            }
            switch p.eyes {
            case .happy: arc(0, 10, 73, -69, 8)
            case .shut: arc(0, 0, 82, 49, 6)
            case .bars: c.setFillColor(ink); c.fill(CGRect(x:-51,y:-10,width:102,height:20))
            case .half:
                oval(0, 9, 44, 37, ink)
                arc(0, -6, 70, 0, 6)
            case .pinch,
                 .wink where side > 0:
                arc(0, -10, 68, -5, 7, slope: -24)
                arc(0, 11, 68, -3, 7, slope: 21)
            default:
                oval(0, 0, p.eyeWidth, p.eyeHeight, ink)
            }
            switch p.brows {
            case .up: arc(0, -65, 73, -33, 3.6)
            case .puzzled:
                if side > 0 { arc(0, -78, 84, -33) }
                else { arc(0, -43, 77, 3, 5, slope: -7) }
            case .sad: arc(5, -73, 83, 18, 4, slope: 42)
            case .stern: arc(0, -32, 103, 3, 7, slope: -32)
            case .flat: arc(0, -55, 97, 0, 4)
            case .none: break
            }
            if p.worried { arc(-17, 48, 44, 9, 2.7, slope: 21) }
            c.restoreGState()
        }
        c.saveGState()
        c.translateBy(x: p.mouthX, y: 68 + p.mouthY)
        drawMouth(p)
        c.restoreGState()
        if let dot = p.pixel {
            c.setFillColor(inside)
            c.fill(CGRect(x:dot.x-12, y:dot.y-12, width:24, height:24))
        }
    }

    func drawMouth(_ p: Pose) {
        let sad = p.curve < 0 || p.surprise
        if p.mouth == .closed {
            arc(0, 0, p.width, p.curve, p.eyes == .bars ? 10 : 4.2)
            if p.chewing {
                for side in [-1.0, 1.0] { arc(side*56, 0, 21, 14, 3, slope: -side*24) }
            }
            return
        }
        if p.mouth == .oo || p.mouth == .oh {
            let w = p.mouth == .oo ? 33.0 : 78.0
            let h = w * (p.surprise ? 1.17 : 0.95)
            let path = CGPath(ellipseIn: CGRect(x:-w/2, y:-h/2, width:w, height:h), transform:nil)
            fillMouth(path, width: w, height: h, teeth: false, tongueVisible: w > 40)
            return
        }
        let w: Double, h: Double
        switch p.mouth {
        case .teeth: (w,h) = (237,65)
        case .small: (w,h) = (143,47)
        case .ee: (w,h) = (226,83)
        case .ah: (w,h) = (198,125)
        default: (w,h) = (303,169)
        }
        // A shallow dip across the teeth and a deeper, rounded lower edge.
        // Invert the silhouette for anxious speech, keeping the teeth on top.
        let path = CGMutablePath()
        path.move(to: CGPoint(x:-0.50, y:-0.21))
        path.addCurve(to: CGPoint(x:-0.34,y:-0.49), control1: CGPoint(x:-0.5,y:-0.46),
                      control2: CGPoint(x:-0.44,y:-0.54))
        path.addCurve(to: CGPoint(x:0.34,y:-0.49), control1: CGPoint(x:-0.08,y:-0.37),
                      control2: CGPoint(x:0.08,y:-0.37))
        path.addCurve(to: CGPoint(x:0.50,y:-0.21), control1: CGPoint(x:0.44,y:-0.54),
                      control2: CGPoint(x:0.5,y:-0.46))
        path.addCurve(to: CGPoint(x:0,y:0.55), control1: CGPoint(x:0.5,y:0.17),
                      control2: CGPoint(x:0.30,y:0.55))
        path.addCurve(to: CGPoint(x:-0.50,y:-0.21), control1: CGPoint(x:-0.30,y:0.55),
                      control2: CGPoint(x:-0.5,y:0.17))
        path.closeSubpath()
        var transform = CGAffineTransform(scaleX:w,y:sad ? -h : h)
        fillMouth(path.copy(using: &transform)!, width: w, height: h,
                  teeth: true, tongueVisible: p.mouth != .teeth && p.mouth != .small,
                  grin: p.mouth == .teeth, sad: sad)
    }

    func fillMouth(_ path: CGPath, width w: Double, height h: Double, teeth: Bool,
                   tongueVisible: Bool, grin: Bool = false, sad: Bool = false) {
        c.saveGState()
        c.addPath(path); c.clip()
        c.setFillColor(grin ? white : inside)
        c.fill(CGRect(x:-w, y:-h, width:w*2, height:h*2))
        if tongueVisible { oval(0.06*w,0.56*h,0.64*w,0.64*h,tongue) }
        if grin {
            arc(0, sad ? 8 : -9, w*1.14, sad ? -28 : 34, 3.6)
        } else if teeth {
            let edge = CGMutablePath()
            edge.move(to: CGPoint(x:-w*0.48, y:-h))
            edge.addLine(to: CGPoint(x:-w*0.45,y:-h*0.29))
            edge.addQuadCurve(to: CGPoint(x:w*0.45,y:-h*0.29),
                              control: CGPoint(x:0,y:sad ? -h*0.13 : h*0.085))
            edge.addLine(to: CGPoint(x:w*0.48,y:-h))
            edge.closeSubpath()
            c.addPath(edge); c.setFillColor(white); c.setStrokeColor(ink)
            c.setLineWidth(3.3); c.drawPath(using:.fillStroke)
        }
        c.restoreGState()
        c.addPath(path); c.setStrokeColor(ink); c.setLineWidth(4.2); c.strokePath()
    }
}
