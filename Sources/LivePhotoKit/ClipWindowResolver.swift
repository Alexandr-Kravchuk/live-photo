import CoreMedia
import Foundation

public enum ClipWindowResolver {
    public static func resolve(assetDuration: CMTime, stillTimeSeconds: Double, targetDurationSeconds: Double) throws -> ClipWindow {
        let assetDurationSeconds = CMTimeGetSeconds(assetDuration)
        guard assetDurationSeconds.isFinite, assetDurationSeconds > 0 else {
            throw LivePhotoError.invalidAssetDuration
        }
        guard stillTimeSeconds <= assetDurationSeconds else {
            throw LivePhotoError.stillTimeOutsideAsset(stillTimeSeconds, assetDurationSeconds)
        }
        let normalizedStillTime = min(stillTimeSeconds, max(0, assetDurationSeconds - (1.0 / 600.0)))
        let halfDuration = targetDurationSeconds / 2
        var startSeconds = max(0, normalizedStillTime - halfDuration)
        var endSeconds = min(assetDurationSeconds, startSeconds + targetDurationSeconds)
        if endSeconds >= assetDurationSeconds {
            startSeconds = max(0, endSeconds - targetDurationSeconds)
            endSeconds = assetDurationSeconds
        }
        let stillImageOffsetSeconds = min(max(normalizedStillTime - startSeconds, 0), endSeconds - startSeconds)
        let timescale: CMTimeScale = 600
        return ClipWindow(
            start: CMTime(seconds: startSeconds, preferredTimescale: timescale),
            end: CMTime(seconds: endSeconds, preferredTimescale: timescale),
            stillImageOffset: CMTime(seconds: stillImageOffsetSeconds, preferredTimescale: timescale),
            requestedStillTime: CMTime(seconds: normalizedStillTime, preferredTimescale: timescale)
        )
    }
}
