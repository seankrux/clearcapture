import XCTest
@testable import CaptureCore

final class GestureCommitTests: XCTestCase {
    func testAreaGesturesRejectZeroWidthAndZeroHeightWithoutRejectingArrows() {
        let lines = [
            [UnitPoint(x: 0.5, y: 0.2), UnitPoint(x: 0.5, y: 0.8)],
            [UnitPoint(x: 0.5, y: 0.8), UnitPoint(x: 0.5, y: 0.2)],
            [UnitPoint(x: 0.2, y: 0.5), UnitPoint(x: 0.8, y: 0.5)],
            [UnitPoint(x: 0.8, y: 0.5), UnitPoint(x: 0.2, y: 0.5)]
        ]
        for points in lines {
            for tool in [AnnotationTool.rectangle, .redact] {
                let annotation = Annotation(tool: tool, points: points)
                XCTAssertTrue(annotation.isValid, "Legacy catalog data remains readable")
                XCTAssertFalse(annotation.canCommitGesture, "An area tool needs width and height")
            }
            XCTAssertTrue(Annotation(tool: .arrow, points: points).canCommitGesture)
        }
    }

    func testAreaGesturesAcceptPositiveAreasInEveryDirection() {
        for end in [UnitPoint(x: 0.2, y: 0.2), UnitPoint(x: 0.8, y: 0.2),
                    UnitPoint(x: 0.2, y: 0.8), UnitPoint(x: 0.8, y: 0.8)] {
            for tool in [AnnotationTool.rectangle, .redact] {
                XCTAssertTrue(Annotation(tool: tool, points: [UnitPoint(x: 0.5, y: 0.5), end]).canCommitGesture)
            }
        }
    }
}
