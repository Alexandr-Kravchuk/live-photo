import ArgumentParser
import LivePhotoKit

@available(macOS 10.15, *)
@main
struct LivePhotoCLICommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "live-photo",
        abstract: "Generate and import a Live Photo from a video file.",
        subcommands: [MakeCommand.self]
    )
}
