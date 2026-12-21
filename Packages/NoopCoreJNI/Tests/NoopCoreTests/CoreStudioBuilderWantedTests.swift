import XCTest
@testable import NoopCore
import StrandTraining

/// The exercises a wearer asks for by hand while setting up a plan (`StudioSetup.wanted`).
final class CoreStudioBuilderWantedTests: XCTestCase {
    func testAnExerciseIsAskedForOnceAndTakenBack() {
        var b = StudioBuilderState()
        b.want("bench-press", true)
        b.want("bench-press", true)
        b.want("squat", true)
        XCTAssertEqual(b.setup.wanted, ["bench-press", "squat"])
        b.want("bench-press", false)
        XCTAssertEqual(b.setup.wanted, ["squat"])
        b.want("never-asked", false)
        XCTAssertEqual(b.setup.wanted, ["squat"])
    }
}
