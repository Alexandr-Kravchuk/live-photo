import Foundation
import Photos

public enum PhotosAuthorizer {
    public static func ensureReadWriteAccess() async throws {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        switch status {
        case .authorized, .limited:
            return
        case .notDetermined:
            let resolvedStatus = await withCheckedContinuation { continuation in
                PHPhotoLibrary.requestAuthorization(for: .readWrite) { authorizationStatus in
                    continuation.resume(returning: authorizationStatus)
                }
            }
            switch resolvedStatus {
            case .authorized, .limited:
                return
            case .restricted:
                throw LivePhotoError.photosAuthorizationRestricted
            default:
                throw LivePhotoError.photosAuthorizationDenied
            }
        case .restricted:
            throw LivePhotoError.photosAuthorizationRestricted
        default:
            throw LivePhotoError.photosAuthorizationDenied
        }
    }
}

public final class PhotosImporter {
    public init() {}

    public func importLivePhoto(photoURL: URL, videoURL: URL) async throws -> String {
        try await PhotosAuthorizer.ensureReadWriteAccess()
        return try await withCheckedThrowingContinuation { continuation in
            var localIdentifier: String?
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, fileURL: photoURL, options: nil)
                request.addResource(with: .pairedVideo, fileURL: videoURL, options: nil)
                localIdentifier = request.placeholderForCreatedAsset?.localIdentifier
            }, completionHandler: { success, error in
                if let error {
                    continuation.resume(throwing: LivePhotoError.photosImportFailed(error.localizedDescription))
                    return
                }
                guard success, let localIdentifier else {
                    continuation.resume(throwing: LivePhotoError.photosImportFailed("Unknown Photos import failure."))
                    return
                }
                continuation.resume(returning: localIdentifier)
            })
        }
    }
}
