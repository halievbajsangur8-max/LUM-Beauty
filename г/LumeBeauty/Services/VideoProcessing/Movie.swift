import AVFoundation
import CoreImage
import LumeCore

enum Movie {
    static func duration(_ url: URL) async throws -> Double {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard duration.isFinite, duration > 0, !tracks.isEmpty
        else { throw StudioError.media }
        return duration
    }

    static func composition(_ asset: AVAsset, _ recipe: Recipe, seconds: Double) -> AVVideoComposition {
        let stream = FaceStream()
        return AVVideoComposition(asset: asset) { request in
            let time = request.compositionTime.seconds
            let original = request.sourceImage
            guard time >= seconds * recipe.from, time <= seconds * recipe.to else {
                request.finish(with: original, context: StudioEngine.context)
                return
            }
            do {
                let found =
                    recipe.faces.isEmpty
                    ? [] : try stream.detect(original.aligned, at: time, stabilize: recipe.lock)
                let result = StudioEngine.render(original, recipe, faces: found, movie: true)
                request.finish(with: result, context: StudioEngine.context)
            } catch { request.finish(with: error) }
        }
    }

    struct Options {
        var edge = 720
        var hevc = false
        var mbps = 5.0
        var premium: Bool { edge > 720 || hevc || mbps > 6 }
    }

    static func export(
        _ url: URL, recipe: Recipe, options: Options,
        progress: @escaping @MainActor (Double) -> Void
    ) async throws -> URL {
        let asset = AVURLAsset(url: url)
        let seconds = try await duration(url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw StudioError.media }
        let audio = try await asset.loadTracks(withMediaType: .audio).first
        let comp = composition(asset, recipe, seconds: seconds)
        let size = comp.renderSize
        guard size.width > 0, size.height > 0 else { throw StudioError.media }
        let ratio = min(
            1, CGFloat(options.edge) / min(size.width, size.height),
            CGFloat(options.edge) * 16 / 9 / max(size.width, size.height))
        let width = Int(size.width * ratio / 2) * 2
        let height = Int(size.height * ratio / 2) * 2
        let start = CMTime(seconds: seconds * recipe.start, preferredTimescale: 60000)
        let end = CMTime(seconds: seconds * recipe.end, preferredTimescale: 60000)
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: start, end: end)
        let video = AVAssetReaderVideoCompositionOutput(
            videoTracks: [track],
            videoSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        video.videoComposition = comp
        video.alwaysCopiesSampleData = false
        let destination = Scratch.url("mp4")
        let writer = try AVAssetWriter(outputURL: destination, fileType: .mp4)
        var finished = false
        defer {
            if !finished {
                if reader.status == .reading { reader.cancelReading() }
                if writer.status == .writing { writer.cancelWriting() }
                try? FileManager.default.removeItem(at: destination)
            }
        }
        let settings: [String: Any] = [
            AVVideoCodecKey: options.hevc ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
            AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: Int(options.mbps * 1_000_000)],
        ]
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else {
            throw StudioError.unavailable
        }
        let encoder = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        var streams: [(AVAssetReaderOutput, AVAssetWriterInput)] = [(video, encoder)]
        if let audio {
            let sound = AVAssetReaderTrackOutput(
                track: audio, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM])
            let aac = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2,
                    AVEncoderBitRateKey: 160000,
                ])
            streams.append((sound, aac))
        }
        for (output, input) in streams {
            guard reader.canAdd(output), writer.canAdd(input) else { throw StudioError.unavailable }
            reader.add(output)
            writer.add(input)
        }
        guard reader.startReading(), writer.startWriting() else {
            throw writer.error ?? reader.error ?? StudioError.render
        }
        writer.startSession(atSourceTime: start)
        var reported = -1.0
        var lastWrite = ContinuousClock.now
        while !streams.isEmpty {
            try Task.checkCancellation()
            guard writer.status == .writing, reader.status != .failed else {
                throw writer.error ?? reader.error ?? StudioError.render
            }
            var idle = true
            for index in streams.indices.reversed() {
                let (output, input) = streams[index]
                guard input.isReadyForMoreMediaData else { continue }
                idle = false
                guard let sample = output.copyNextSampleBuffer() else {
                    if let error = reader.error { throw error }
                    input.markAsFinished()
                    streams.remove(at: index)
                    continue
                }
                guard input.append(sample) else { throw writer.error ?? StudioError.render }
                if input.mediaType == .video {
                    let fraction =
                        (CMSampleBufferGetPresentationTimeStamp(sample).seconds - start.seconds)
                        / (end.seconds - start.seconds)
                    if fraction - reported > 0.01 {
                        reported = fraction
                        await progress(max(0, min(0.99, fraction)))
                    }
                }
            }
            if idle {
                if lastWrite.duration(to: .now) > .seconds(60) { throw StudioError.render }
                try await Task.sleep(for: .milliseconds(4))
            } else {
                lastWrite = .now
            }
        }
        writer.endSession(atSourceTime: end)
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? StudioError.render }
        try Task.checkCancellation()
        finished = true
        return destination
    }
}
