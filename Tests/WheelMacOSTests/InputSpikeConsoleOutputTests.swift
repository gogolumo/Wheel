import XCTest
@testable import WheelMacOS

final class InputSpikeConsoleOutputTests: XCTestCase {
    private let privatePath = "/Users/private-account/Documents/Wheel/evidence.json"
    private let privateError = "permission denied for Apple Development: Private Person"

    func testShareableOutputRedactsCoordinatesAndDisplacements() {
        let began = InputSpikeConsoleOutput.triggerBegan(
            x: 1234.5,
            y: 678.9,
            shareableOutput: true
        )
        let ended = InputSpikeConsoleOutput.triggerEnded(
            direction: "RIGHT",
            horizontal: 432.1,
            vertical: -98.7,
            duration: 1.25,
            shareableOutput: true
        )

        XCTAssertEqual(began, "BEGIN")
        XCTAssertEqual(ended, "END   RIGHT duration=1.250s")
        XCTAssertFalse(ended.contains("432.1"))
        XCTAssertFalse(ended.contains("98.7"))
    }

    func testShareableOutputRedactsPathsAndSystemErrors() {
        let evidence = InputSpikeConsoleOutput.evidenceJSON(
            path: privatePath,
            shareableOutput: true
        )
        let writeFailure = InputSpikeConsoleOutput.jsonWriteFailure(
            errorDescription: privateError,
            shareableOutput: true
        )
        let monitorFailure = InputSpikeConsoleOutput.monitorStartFailure(
            errorDescription: privateError,
            shareableOutput: true
        )

        XCTAssertEqual(evidence, "Evidence JSON written.")
        XCTAssertEqual(writeFailure, "Unable to write evidence JSON.\n")
        XCTAssertEqual(monitorFailure, "Unable to start monitor.\n")
        XCTAssertFalse([evidence, writeFailure, monitorFailure].joined().contains("private"))
    }

    func testDiagnosticOutputRemainsAvailableOutsideShareableMode() {
        XCTAssertTrue(
            InputSpikeConsoleOutput.evidenceJSON(
                path: privatePath,
                shareableOutput: false
            ).contains(privatePath)
        )
        XCTAssertTrue(
            InputSpikeConsoleOutput.monitorStartFailure(
                errorDescription: privateError,
                shareableOutput: false
            ).contains(privateError)
        )
    }
}
