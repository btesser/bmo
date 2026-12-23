import XCTest
@testable import FaceApp

final class WorkDisplayTests: XCTestCase {
    func testRotation() throws {
        var display = WorkDisplay()
        display.begin(at:0)
        let first = display.pattern
        display.advance(at:3.99)
        XCTAssertEqual(display.pattern, first)
        var seen = Set<WorkDisplay.Pattern>()
        for i in WorkDisplay.Pattern.allCases.indices {
            display.advance(at:Double(i)*4)
            XCTAssertTrue(seen.insert(try XCTUnwrap(display.pattern)).inserted)
        }
        let last = display.pattern
        display.begin(at:100)
        XCTAssertNotEqual(display.pattern,last)
    }

    func testWrap() {
        let token = String(repeating:"x",count:80)
        let rows = WorkDisplay.wrap("YOU> hello\n" + token)
        XCTAssertEqual(rows.map(\.count),[10,36,36,8])
        XCTAssertEqual(rows.dropFirst().joined(),token)
    }
}
