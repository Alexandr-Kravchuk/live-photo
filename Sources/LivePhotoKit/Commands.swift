import ArgumentParser
import Foundation

@available(macOS 10.15, *)
public struct MakeCommand: AsyncParsableCommand {
    public static let configuration = CommandConfiguration(
        commandName: "make",
        abstract: "Create a Live Photo asset in Photos from a source video."
    )

    @Option(name: .long, help: "Absolute path to the input video file.")
    public var input: String

    @Option(name: .long, help: "Still frame timestamp in seconds.")
    public var time: Double = 0

    @Option(name: .long, help: "Target motion duration in seconds.")
    public var duration: Double = 3

    public init() {}

    public init(input: String, time: Double = 0, duration: Double = 3) {
        self.input = input
        self.time = time
        self.duration = duration
    }

    public func validatedRequest() throws -> LivePhotoRequest {
        try LivePhotoRequest(inputPath: input, stillTimeSeconds: time, targetDurationSeconds: duration)
    }

    public func run() async throws {
        let request = try validatedRequest()
        let result = try await LivePhotoService().make(request: request)
        print(result.prettyJSON)
    }
}
