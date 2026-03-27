import XCTest
@testable import LivePhotoKit

final class CommandParsingTests: XCTestCase {
    func testMakeCommandParsesDefaults() throws {
        let command = try MakeCommand.parse(["--input", "/tmp/input.mp4"])
        XCTAssertEqual(command.input, "/tmp/input.mp4")
        XCTAssertEqual(command.time, 0)
        XCTAssertEqual(command.duration, 3)
    }

    func testMakeCommandParsesCustomValues() throws {
        let command = try MakeCommand.parse(["--input", "/tmp/input.mp4", "--time", "1.25", "--duration", "2.5"])
        XCTAssertEqual(command.input, "/tmp/input.mp4")
        XCTAssertEqual(command.time, 1.25)
        XCTAssertEqual(command.duration, 2.5)
    }

    func testValidatedRequestRejectsNegativeDuration() {
        let command = MakeCommand(input: "/tmp/input.mp4", time: 0, duration: -1)
        XCTAssertThrowsError(try command.validatedRequest())
    }
}
