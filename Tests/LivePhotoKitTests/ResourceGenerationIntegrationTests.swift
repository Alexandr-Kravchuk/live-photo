import AVFoundation
import CoreMedia
import ImageIO
import XCTest
@testable import LivePhotoKit

final class ResourceGenerationIntegrationTests: XCTestCase {
    let sampleVideoPath = "/Users/a.kravchuk/Downloads/Додавання_динаміки_та_фар_до_відео.mp4"

    func testGeneratedResourcesContainExpectedMetadata() async throws {
        guard FileManager.default.fileExists(atPath: sampleVideoPath) else {
            throw XCTSkip("Sample video is not available at \(sampleVideoPath)")
        }
        let request = try LivePhotoRequest(inputPath: sampleVideoPath, stillTimeSeconds: 0, targetDurationSeconds: 3)
        let service = LivePhotoService()
        let resources = try await service.generateResources(request: request)
        defer { try? service.cleanup(resources: resources) }
        try assertPhotoMetadata(resources: resources)
        try await assertVideoMetadata(resources: resources)
    }

    func assertPhotoMetadata(resources: GeneratedResources) throws {
        guard let source = CGImageSourceCreateWithURL(resources.photoURL as CFURL, nil) else {
            XCTFail("Failed to read generated JPEG.")
            return
        }
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            XCTFail("Failed to read JPEG properties.")
            return
        }
        let makerAppleDictionary = properties[kCGImagePropertyMakerAppleDictionary] as? [String: Any]
        XCTAssertEqual(makerAppleDictionary?["17"] as? String, resources.contentIdentifier)
    }

    func assertVideoMetadata(resources: GeneratedResources) async throws {
        let asset = AVURLAsset(url: resources.videoURL)
        let metadata = try await asset.load(.metadata)
        let contentIdentifierItem = AVMetadataItem.metadataItems(
            from: metadata,
            filteredByIdentifier: .quickTimeMetadataContentIdentifier
        ).first
        let contentIdentifier = try await contentIdentifierItem?.load(.stringValue)
        XCTAssertEqual(contentIdentifier, resources.contentIdentifier)
        let metadataTracks = try await asset.loadTracks(withMediaType: .metadata)
        XCTAssertFalse(metadataTracks.isEmpty)
        var groups: [AVTimedMetadataGroup] = []
        for track in metadataTracks {
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
            let adaptor = AVAssetReaderOutputMetadataAdaptor(assetReaderTrackOutput: output)
            XCTAssertTrue(reader.canAdd(output))
            reader.add(output)
            XCTAssertTrue(reader.startReading())
            while let group = adaptor.nextTimedMetadataGroup() {
                groups.append(group)
            }
        }
        let stillGroup = groups.first { group in
            group.items.contains { $0.identifier?.rawValue == "mdta/com.apple.quicktime.still-image-time" }
        }
        let orientationGroup = groups.first { group in
            group.items.contains { $0.identifier?.rawValue == "mdta/com.apple.quicktime.video-orientation" }
        }
        XCTAssertNotNil(stillGroup)
        XCTAssertNotNil(orientationGroup)
        XCTAssertEqual(CMTimeGetSeconds(stillGroup?.timeRange.start ?? .invalid), resources.clipWindow.stillImageOffsetSeconds, accuracy: 0.02)
        let stillValue = try await stillGroup?.items.first?.load(.numberValue)
        XCTAssertEqual(stillValue?.intValue, -1)
        XCTAssertEqual(CMTimeGetSeconds(orientationGroup?.timeRange.start ?? .invalid), 0, accuracy: 0.02)
    }
}
