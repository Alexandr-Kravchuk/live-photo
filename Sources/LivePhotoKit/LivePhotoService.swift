import AVFoundation
import Foundation

public final class LivePhotoService {
    public init() {}

    public func generateResources(request: LivePhotoRequest) async throws -> GeneratedResources {
        let asset = AVURLAsset(url: request.inputURL)
        let assetDuration = try await asset.load(.duration)
        let clipWindow = try ClipWindowResolver.resolve(
            assetDuration: assetDuration,
            stillTimeSeconds: request.stillTimeSeconds,
            targetDurationSeconds: request.targetDurationSeconds
        )
        let contentIdentifier = UUID().uuidString.uppercased()
        let workingDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("live-photo-\(contentIdentifier)", isDirectory: true)
        try FileManager.default.createDirectory(at: workingDirectory, withIntermediateDirectories: true)
        let photoURL = workingDirectory.appendingPathComponent("\(contentIdentifier).jpg")
        let videoURL = workingDirectory.appendingPathComponent("\(contentIdentifier).mov")
        try await StillImageWriter.writeJPEG(from: asset, at: clipWindow.requestedStillTime, contentIdentifier: contentIdentifier, to: photoURL)
        try await VideoClipWriter.writeVideo(from: asset, clipWindow: clipWindow, contentIdentifier: contentIdentifier, to: videoURL)
        return GeneratedResources(
            photoURL: photoURL,
            videoURL: videoURL,
            contentIdentifier: contentIdentifier,
            clipWindow: clipWindow,
            workingDirectory: workingDirectory
        )
    }

    public func importIntoPhotos(resources: GeneratedResources) async throws -> String {
        try await PhotosImporter().importLivePhoto(photoURL: resources.photoURL, videoURL: resources.videoURL)
    }

    public func cleanup(resources: GeneratedResources) throws {
        if FileManager.default.fileExists(atPath: resources.workingDirectory.path) {
            try FileManager.default.removeItem(at: resources.workingDirectory)
        }
    }

    public func make(request: LivePhotoRequest) async throws -> LivePhotoResult {
        let resources = try await generateResources(request: request)
        defer { try? cleanup(resources: resources) }
        let localIdentifier = try await importIntoPhotos(resources: resources)
        return LivePhotoResult(
            status: "success",
            input: request.inputURL.path,
            clipStartSeconds: resources.clipWindow.startSeconds,
            clipEndSeconds: resources.clipWindow.endSeconds,
            stillImageOffsetSeconds: resources.clipWindow.stillImageOffsetSeconds,
            contentIdentifier: resources.contentIdentifier,
            photoLibraryLocalIdentifier: localIdentifier
        )
    }
}
