import XCTest
import AVFoundation
@testable import BMOFace

final class FaceTests: XCTestCase {
    func testSilenceAndTone() {
        XCTAssertEqual(SpeechTrack.analyze([], sampleRate: 48000), .pause)
        XCTAssertEqual(SpeechTrack.analyze([Float](repeating:0,count:4000), sampleRate:48000), .pause)
        let phase = 2.0 * Double.pi * 300.0 / 48000.0
        let wave = (0..<4000).map { Float(0.12 * sin(Double($0) * phase)) }
        XCTAssertEqual(SpeechTrack.analyze(wave, sampleRate:48000).mouth, .oh)
        XCTAssertEqual(SpeechTrack.analyze(wave, sampleRate:0), .pause)
    }

    func testFileCuesRespectPlaybackClock() throws {
        let url = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/Noire.wav")
        let track = try SpeechTrack(url:url)
        XCTAssertEqual(track.duration,5.8,accuracy:0.01)
        XCTAssertEqual(track.cues.count,70)
        XCTAssertEqual(track.cue(at:0), .pause)
        XCTAssertEqual(track.cue(at:-1), .pause)
        XCTAssertEqual(track.cue(at:track.duration), .pause)
        XCTAssertEqual(track.cue(at:.nan), .pause)
        XCTAssertGreaterThan(Set(track.cues.map(\.mouth)).count, 4)
        for i in track.cues.indices {
            XCTAssertEqual(track.cue(at:(Double(i)+0.1)/12),track.cues[i])
        }
    }

    func testBlinksAndGaze() {
        XCTAssertEqual(Pose(Performance(time:2.92)).eyes, .shut)
        XCTAssertEqual(Pose(Performance(time:3.0)).eyes, .dots)
        let p = Pose(Performance(gaze:CGPoint(x:2,y:-2)))
        XCTAssertEqual(p.dx,52)
        XCTAssertEqual(p.dy,-34)
    }

    func testSpeechOverridesAndSnack() {
        XCTAssertNotNil(Pose(Performance(.pixelSnack,time:1)).pixel)
        XCTAssertTrue(Pose(Performance(.pixelSnack,time:2.6)).chewing)
        for expression in BMOFace.Expression.allCases {
            for mouth in Mouth.allCases {
                let p = Pose(Performance(expression,time:1,mouth:mouth))
                XCTAssertEqual(p.mouth,mouth)
                XCTAssertNil(p.pixel)
            }
        }
    }

    func testDemoAndLoop() {
        XCTAssertEqual(Showcase.dialogue(at:0).mouth,.closed)
        XCTAssertEqual(Showcase.dialogue(at:0.3).mouth,.teeth)
        XCTAssertNil(Showcase.dialogue(at:6).mouth)
        var seen = Set<BMOFace.Expression>()
        for i in 0..<Int(Showcase.duration * 12) {
            seen.insert(Showcase.frame(at:Double(i)/12).expression)
        }
        XCTAssertEqual(seen,Set(BMOFace.Expression.allCases))
        XCTAssertEqual(Showcase.frame(at:Showcase.duration).expression,.idle)
    }

    func testMintToEveryEdge() throws {
        for (w,h) in [(320,240),(480,180),(192,350)] {
            let c = try XCTUnwrap(CGContext(data:nil,width:w,height:h,bitsPerComponent:8,
                bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),
                bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
            let pixels = try XCTUnwrap(c.data).assumingMemoryBound(to:UInt8.self)
            for expression in BMOFace.Expression.allCases {
                FaceRenderer.draw(Performance(expression,time:0.25),in:c,size:CGSize(width:w,height:h))
                for i in [0,w-1,w*(h-1),w*h-1] {
                    XCTAssertEqual(pixels[4*i+3],255)
                    XCTAssertGreaterThan(pixels[4*i+1],pixels[4*i])
                }
            }
        }
    }
}
