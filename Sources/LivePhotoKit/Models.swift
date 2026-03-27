import AVFoundation
import CoreMedia
import Foundation

public struct LivePhotoRequest: Equatable, Sendable {
    public let inputURL: URL
    public let stillTimeSeconds: Double
    public let targetDurationSeconds: Double

    public init(inputPath: String, stillTimeSeconds: Double, targetDurationSeconds: Double) throws {
        let expandedPath = (inputPath as NSString).expandingTildeInPath
        let inputURL = URL(fileURLWithPath: expandedPath).standardizedFileURL
        guard FileManager.default.fileExists(atPath: inputURL.path) else {
            throw LivePhotoError.invalidInputPath(expandedPath)
        }
        guard stillTimeSeconds >= 0 else {
            throw LivePhotoError.invalidStillTime(stillTimeSeconds)
        }
        guard targetDurationSeconds > 0 else {
            throw LivePhotoError.invalidDuration(targetDurationSeconds)
        }
        self.inputURL = inputURL
        self.stillTimeSeconds = stillTimeSeconds
        self.targetDurationSeconds = targetDurationSeconds
    }
}

public struct ClipWindow: Equatable {
    public let start: CMTime
    public let end: CMTime
    public let stillImageOffset: CMTime
    public let requestedStillTime: CMTime

    public var duration: CMTime {
        end - start
    }

    public var startSeconds: Double {
        CMTimeGetSeconds(start)
    }

    public var endSeconds: Double {
        CMTimeGetSeconds(end)
    }

    public var stillImageOffsetSeconds: Double {
        CMTimeGetSeconds(stillImageOffset)
    }
}

public struct GeneratedResources {
    public let photoURL: URL
    public let videoURL: URL
    public let contentIdentifier: String
    public let clipWindow: ClipWindow
    public let workingDirectory: URL
}

public struct LivePhotoResult: Encodable {
    public let status: String
    public let input: String
    public let clipStartSeconds: Double
    public let clipEndSeconds: Double
    public let stillImageOffsetSeconds: Double
    public let contentIdentifier: String
    public let photoLibraryLocalIdentifier: String
}

extension LivePhotoResult {
    public var prettyJSON: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try? encoder.encode(self)
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }
}

public enum LivePhotoError: LocalizedError {
    case invalidInputPath(String)
    case invalidStillTime(Double)
    case invalidDuration(Double)
    case invalidAssetDuration
    case stillTimeOutsideAsset(Double, Double)
    case missingVideoTrack
    case imageGenerationFailed(String)
    case imageDestinationCreationFailed
    case imageDestinationFinalizeFailed
    case readerFailed(String)
    case writerFailed(String)
    case metadataSetupFailed(String)
    case photosAuthorizationDenied
    case photosAuthorizationRestricted
    case photosImportFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidInputPath(let path):
            return "Input file does not exist: \(path)"
        case .invalidStillTime(let seconds):
            return "Still frame time must be >= 0 seconds. Received: \(seconds)"
        case .invalidDuration(let seconds):
            return "Clip duration must be > 0 seconds. Received: \(seconds)"
        case .invalidAssetDuration:
            return "Input asset duration is invalid."
        case .stillTimeOutsideAsset(let stillTime, let duration):
            return "Still frame time \(stillTime) is outside asset duration \(duration)."
        case .missingVideoTrack:
            return "Input asset does not contain a video track."
        case .imageGenerationFailed(let details):
            return "Failed to generate still image: \(details)"
        case .imageDestinationCreationFailed:
            return "Failed to create JPEG destination."
        case .imageDestinationFinalizeFailed:
            return "Failed to finalize JPEG file."
        case .readerFailed(let details):
            return "Failed to read media samples: \(details)"
        case .writerFailed(let details):
            return "Failed to write Live Photo video: \(details)"
        case .metadataSetupFailed(let details):
            return "Failed to set up Live Photo metadata: \(details)"
        case .photosAuthorizationDenied:
            return "Photos access was denied. Allow access for this process in System Settings > Privacy & Security > Photos."
        case .photosAuthorizationRestricted:
            return "Photos access is restricted for this process."
        case .photosImportFailed(let details):
            return "Failed to import Live Photo into Photos: \(details)"
        }
    }
}
