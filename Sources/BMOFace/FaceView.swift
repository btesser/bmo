import AppKit

open class FaceView: NSView {
    public override var isFlipped: Bool { true }
    public override var isOpaque: Bool { true }
    public var frameToDraw = Performance() {
        didSet {
            let pose = Pose(frameToDraw)
            if pose.glitch || pose != Pose(oldValue) { needsDisplay = true }
        }
    }
    public override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        FaceRenderer.draw(frameToDraw, in: c, size: bounds.size)
    }
}
