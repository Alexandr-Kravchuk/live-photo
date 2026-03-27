import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum StillImageWriter {
    public static func writeJPEG(from asset: AVAsset, at stillTime: CMTime, contentIdentifier: String, to outputURL: URL) async throws {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let image: CGImage
        do {
            image = try await generator.image(at: stillTime).image
        } catch {
            throw LivePhotoError.imageGenerationFailed(error.localizedDescription)
        }
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }
        guard let destination = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw LivePhotoError.imageDestinationCreationFailed
        }
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 1.0,
            kCGImagePropertyMakerAppleDictionary: ["17": contentIdentifier]
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw LivePhotoError.imageDestinationFinalizeFailed
        }
    }
}
