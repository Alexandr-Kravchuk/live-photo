@preconcurrency import AVFoundation
import AudioToolbox
import CoreGraphics
import CoreMedia
import Foundation

public enum VideoClipWriter {
    public static func writeVideo(from asset: AVAsset, clipWindow: ClipWindow, contentIdentifier: String, to outputURL: URL) async throws {
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }
        let context = try await buildCompositionContext(from: asset, clipWindow: clipWindow)
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        writer.movieTimeScale = 600
        writer.metadata = [contentIdentifierMetadataItem(contentIdentifier: contentIdentifier)]
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings(for: context.renderSize))
        videoInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(videoInput) else {
            throw LivePhotoError.writerFailed("Cannot add video input.")
        }
        writer.add(videoInput)
        let videoReader = try AVAssetReader(asset: context.composition)
        let videoOutput = AVAssetReaderVideoCompositionOutput(
            videoTracks: [context.videoTrack],
            videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)]
        )
        videoOutput.videoComposition = context.videoComposition
        videoOutput.alwaysCopiesSampleData = false
        guard videoReader.canAdd(videoOutput) else {
            throw LivePhotoError.readerFailed("Cannot add video output.")
        }
        videoReader.add(videoOutput)
        var audioReader: AVAssetReader?
        var audioOutput: AVAssetReaderTrackOutput?
        var audioInput: AVAssetWriterInput?
        if let compositionAudioTrack = context.audioTrack, let audioSettings = context.audioSettings {
            let createdAudioReader = try AVAssetReader(asset: context.composition)
            let createdAudioOutput = AVAssetReaderTrackOutput(
                track: compositionAudioTrack,
                outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM]
            )
            createdAudioOutput.alwaysCopiesSampleData = false
            guard createdAudioReader.canAdd(createdAudioOutput) else {
                throw LivePhotoError.readerFailed("Cannot add audio output.")
            }
            createdAudioReader.add(createdAudioOutput)
            let createdAudioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            createdAudioInput.expectsMediaDataInRealTime = false
            guard writer.canAdd(createdAudioInput) else {
                throw LivePhotoError.writerFailed("Cannot add audio input.")
            }
            writer.add(createdAudioInput)
            audioReader = createdAudioReader
            audioOutput = createdAudioOutput
            audioInput = createdAudioInput
        }
        let (stillImageMetadataInput, stillImageMetadataAdaptor) = try metadataWriterComponents(
            writer: writer,
            identifier: "mdta/com.apple.quicktime.still-image-time",
            dataType: kCMMetadataBaseDataType_SInt8 as String
        )
        let (videoOrientationMetadataInput, videoOrientationMetadataAdaptor) = try metadataWriterComponents(
            writer: writer,
            identifier: "mdta/com.apple.quicktime.video-orientation",
            dataType: kCMMetadataBaseDataType_SInt16 as String
        )
        guard writer.startWriting() else {
            throw LivePhotoError.writerFailed(writer.error?.localizedDescription ?? "Unknown error")
        }
        writer.startSession(atSourceTime: .zero)
        try appendStillImageMetadata(
            adaptor: stillImageMetadataAdaptor,
            input: stillImageMetadataInput,
            stillImageOffset: clipWindow.stillImageOffset
        )
        try appendVideoOrientationMetadata(
            adaptor: videoOrientationMetadataAdaptor,
            input: videoOrientationMetadataInput,
            videoOrientation: context.videoOrientation,
            duration: context.composition.duration
        )
        guard videoReader.startReading() else {
            throw LivePhotoError.readerFailed(videoReader.error?.localizedDescription ?? "Unknown error")
        }
        if let audioReader, let audioOutput, let audioInput {
            guard audioReader.startReading() else {
                throw LivePhotoError.readerFailed(audioReader.error?.localizedDescription ?? "Unknown error")
            }
            async let videoAppend: Void = appendSamples(from: videoOutput, to: videoInput, reader: videoReader, writer: writer, queueLabel: "live-photo.video")
            async let audioAppend: Void = appendSamples(from: audioOutput, to: audioInput, reader: audioReader, writer: writer, queueLabel: "live-photo.audio")
            do {
                try await videoAppend
                try await audioAppend
            } catch {
                videoReader.cancelReading()
                audioReader.cancelReading()
                throw error
            }
            if audioReader.status == .failed {
                throw LivePhotoError.readerFailed(audioReader.error?.localizedDescription ?? "Unknown error")
            }
        } else {
            try await appendSamples(from: videoOutput, to: videoInput, reader: videoReader, writer: writer, queueLabel: "live-photo.video")
        }
        if videoReader.status == .failed {
            throw LivePhotoError.readerFailed(videoReader.error?.localizedDescription ?? "Unknown error")
        }
        try await finishWriting(writer)
        if writer.status != .completed {
            throw LivePhotoError.writerFailed(writer.error?.localizedDescription ?? "Unknown error")
        }
    }

    private struct CompositionContext {
        let composition: AVMutableComposition
        let videoTrack: AVMutableCompositionTrack
        let audioTrack: AVMutableCompositionTrack?
        let audioSettings: [String: Any]?
        let videoComposition: AVMutableVideoComposition
        let videoOrientation: Int16
        let renderSize: CGSize
    }

    private static func buildCompositionContext(from asset: AVAsset, clipWindow: ClipWindow) async throws -> CompositionContext {
        let timeRange = CMTimeRange(start: clipWindow.start, end: clipWindow.end)
        let composition = AVMutableComposition()
        let sourceVideoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let sourceVideoTrack = sourceVideoTracks.first else {
            throw LivePhotoError.missingVideoTrack
        }
        guard let compositionVideoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw LivePhotoError.writerFailed("Cannot create composition video track.")
        }
        try compositionVideoTrack.insertTimeRange(timeRange, of: sourceVideoTrack, at: .zero)
        let transform = try await sourceVideoTrack.load(.preferredTransform)
        let renderSize = try await renderSize(for: sourceVideoTrack)
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: composition.duration)
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compositionVideoTrack)
        layerInstruction.setTransform(transform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        let videoComposition = AVMutableVideoComposition()
        videoComposition.instructions = [instruction]
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)
        var compositionAudioTrack: AVMutableCompositionTrack?
        var resolvedAudioSettings: [String: Any]?
        let sourceAudioTracks = try await asset.loadTracks(withMediaType: .audio)
        if let sourceAudioTrack = sourceAudioTracks.first,
           let createdAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try createdAudioTrack.insertTimeRange(timeRange, of: sourceAudioTrack, at: .zero)
            compositionAudioTrack = createdAudioTrack
            resolvedAudioSettings = try await audioSettings(for: sourceAudioTrack)
        }
        return CompositionContext(
            composition: composition,
            videoTrack: compositionVideoTrack,
            audioTrack: compositionAudioTrack,
            audioSettings: resolvedAudioSettings,
            videoComposition: videoComposition,
            videoOrientation: videoOrientation(for: transform),
            renderSize: renderSize
        )
    }

    private static func renderSize(for videoTrack: AVAssetTrack) async throws -> CGSize {
        let naturalSize = try await videoTrack.load(.naturalSize)
        let preferredTransform = try await videoTrack.load(.preferredTransform)
        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        return CGSize(width: max(1, abs(transformedRect.width)).rounded(.up), height: max(1, abs(transformedRect.height)).rounded(.up))
    }

    private static func videoSettings(for renderSize: CGSize) -> [String: Any] {
        let area = renderSize.width * renderSize.height
        let bitRate = max(2_000_000, min(12_000_000, Int(area * 6)))
        return [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(renderSize.width),
            AVVideoHeightKey: Int(renderSize.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitRate,
                AVVideoExpectedSourceFrameRateKey: 30,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoMaxKeyFrameIntervalDurationKey: 1
            ]
        ]
    }

    private static func audioSettings(for audioTrack: AVAssetTrack) async throws -> [String: Any] {
        let formatDescriptions = try await audioTrack.load(.formatDescriptions)
        let description = formatDescriptions.first
        let basicDescription = description.flatMap { CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee }
        let sampleRate = basicDescription?.mSampleRate ?? 44_100
        let channels = Int(basicDescription?.mChannelsPerFrame ?? 2)
        return [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
            AVEncoderBitRateKey: max(64_000, min(192_000, channels * 64_000))
        ]
    }

    private static func contentIdentifierMetadataItem(contentIdentifier: String) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = .quickTimeMetadataContentIdentifier
        item.dataType = kCMMetadataBaseDataType_UTF8 as String
        item.value = contentIdentifier as NSString
        return item.copy() as! AVMetadataItem
    }

    private static func metadataWriterComponents(writer: AVAssetWriter, identifier: String, dataType: String) throws -> (AVAssetWriterInput, AVAssetWriterInputMetadataAdaptor) {
        let specification: NSDictionary = [
            kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier: identifier,
            kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType: dataType
        ]
        var description: CMFormatDescription?
        let status = CMMetadataFormatDescriptionCreateWithMetadataSpecifications(
            allocator: kCFAllocatorDefault,
            metadataType: kCMMetadataFormatType_Boxed,
            metadataSpecifications: [specification] as CFArray,
            formatDescriptionOut: &description
        )
        guard status == noErr, let description else {
            throw LivePhotoError.metadataSetupFailed("CMMetadataFormatDescriptionCreateWithMetadataSpecifications failed with status \(status).")
        }
        let input = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: description)
        input.expectsMediaDataInRealTime = false
        guard writer.canAdd(input) else {
            throw LivePhotoError.writerFailed("Cannot add metadata input.")
        }
        writer.add(input)
        return (input, AVAssetWriterInputMetadataAdaptor(assetWriterInput: input))
    }

    private static func appendStillImageMetadata(
        adaptor: AVAssetWriterInputMetadataAdaptor,
        input: AVAssetWriterInput,
        stillImageOffset: CMTime
    ) throws {
        let item = AVMutableMetadataItem()
        item.identifier = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.still-image-time")
        item.dataType = kCMMetadataBaseDataType_SInt8 as String
        item.value = -1 as NSNumber
        let timeRange = CMTimeRange(start: stillImageOffset, duration: CMTime(value: 1, timescale: 600))
        let group = AVTimedMetadataGroup(items: [item.copy() as! AVMetadataItem], timeRange: timeRange)
        guard adaptor.append(group) else {
            throw LivePhotoError.metadataSetupFailed("Failed to append still-image-time metadata.")
        }
        input.markAsFinished()
    }

    private static func appendVideoOrientationMetadata(
        adaptor: AVAssetWriterInputMetadataAdaptor,
        input: AVAssetWriterInput,
        videoOrientation: Int16,
        duration: CMTime
    ) throws {
        let item = AVMutableMetadataItem()
        item.identifier = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.video-orientation")
        item.dataType = kCMMetadataBaseDataType_SInt16 as String
        item.value = NSNumber(value: videoOrientation)
        let group = AVTimedMetadataGroup(items: [item.copy() as! AVMetadataItem], timeRange: CMTimeRange(start: .zero, duration: duration))
        guard adaptor.append(group) else {
            throw LivePhotoError.metadataSetupFailed("Failed to append video-orientation metadata.")
        }
        input.markAsFinished()
    }

    private static func videoOrientation(for transform: CGAffineTransform) -> Int16 {
        let a = Int(transform.a.rounded())
        let b = Int(transform.b.rounded())
        let c = Int(transform.c.rounded())
        let d = Int(transform.d.rounded())
        switch (a, b, c, d) {
        case (1, 0, 0, 1):
            return 1
        case (-1, 0, 0, -1):
            return 3
        case (0, 1, -1, 0):
            return 6
        case (0, -1, 1, 0):
            return 8
        default:
            return 1
        }
    }

    private static func appendSamples(
        from output: AVAssetReaderOutput,
        to input: AVAssetWriterInput,
        reader: AVAssetReader,
        writer: AVAssetWriter,
        queueLabel: String
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            final class State: @unchecked Sendable {
                var completed = false
            }
            let state = State()
            let queue = DispatchQueue(label: queueLabel)
            input.requestMediaDataWhenReady(on: queue) {
                _ = queue
                if state.completed {
                    return
                }
                while input.isReadyForMoreMediaData {
                    if reader.status == .failed {
                        state.completed = true
                        continuation.resume(throwing: LivePhotoError.readerFailed(reader.error?.localizedDescription ?? "Unknown error"))
                        return
                    }
                    if writer.status == .failed {
                        state.completed = true
                        continuation.resume(throwing: LivePhotoError.writerFailed(writer.error?.localizedDescription ?? "Unknown error"))
                        return
                    }
                    guard let sampleBuffer = output.copyNextSampleBuffer() else {
                        input.markAsFinished()
                        state.completed = true
                        continuation.resume(returning: ())
                        return
                    }
                    guard input.append(sampleBuffer) else {
                        state.completed = true
                        continuation.resume(throwing: LivePhotoError.writerFailed(writer.error?.localizedDescription ?? "Failed to append sample buffer."))
                        return
                    }
                }
            }
        }
    }

    private static func finishWriting(_ writer: AVAssetWriter) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            writer.finishWriting {
                if let error = writer.error {
                    continuation.resume(throwing: LivePhotoError.writerFailed(error.localizedDescription))
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }
}
