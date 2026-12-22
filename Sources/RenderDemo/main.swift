import AppKit
import BMOFace

let args = CommandLine.arguments
let mode = args.dropFirst().first ?? "reel"
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
func render(_ frame: Performance, width: Int, height: Int, icon: Bool = false) -> CGContext {
    let c = CGContext(data:nil, width:width, height:height, bitsPerComponent:8,
                      bytesPerRow:width*4, space:colorSpace,
                      bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x:0,y:Double(height)); c.scaleBy(x:1,y:-1)
    if icon {
        c.scaleBy(x:Double(width)/1000,y:Double(height)/1000)
        let rect = CGRect(x:82,y:82,width:836,height:836)
        c.addPath(CGPath(roundedRect:rect, cornerWidth:187, cornerHeight:187, transform:nil))
        c.clip()
        c.translateBy(x:0,y:75)
        FaceRenderer.draw(frame,in:c,size:CGSize(width:1000,height:1000))
    } else {
        FaceRenderer.draw(frame, in:c, size:CGSize(width:width,height:height))
    }
    return c
}

func png(_ context: CGContext, to path: String) throws {
    let bitmap = NSBitmapImageRep(cgImage:context.makeImage()!)
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:path))
}
switch mode {
case "icon":
    try png(render(Performance(.bashful,time:0.33),width:1024,height:1024,icon:true),to:args[2])
case "sheet":
    let poses = Expression.allCases.map { Performance($0,time: $0 == .glitch ? 0.2 : 0.55) }
        + Mouth.allCases.map { Performance(.idle,mouth:$0) }
        + [Performance(.worried,mouth:.ah), Performance(.surprised,mouth:.wide)]
    for (index,pose) in poses.enumerated() {
        try png(render(pose,width:400,height:300),to:"\(args[2])/pose-\(index).png")
    }
case "analyze":
    let track = try SpeechTrack(url:URL(fileURLWithPath:args[2]))
    print(track.cues.map { $0.mouth.rawValue }.joined(separator:" "))
default:
    let track = ["audio", "thinking"].contains(mode) ? try SpeechTrack(url:URL(fileURLWithPath:args[2])) : nil
    let duration = track?.duration ?? (mode == "reel" ? 6 + Showcase.duration : 6)
    for index in 0..<Int(ceil(duration * 12)) {
        let t = Double(index) / 12
        let frame: Performance
        if let cue = track?.cue(at:t) {
            frame = Performance(mode == "thinking" ? .thinking : .idle,time:t,mouth:cue.mouth,emphasis:cue.emphasis)
        } else { frame = t < 6 ? Showcase.dialogue(at:t) : Showcase.frame(at:t-6) }
        let context = render(frame,width:960,height:720)
        FileHandle.standardOutput.write(Data(bytes:context.data!,count:960*720*4))
    }
}
