import AVFoundation
import CoreImage
import LumeCore

final class Capture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate,
    AVCapturePhotoCaptureDelegate, AVCaptureFileOutputRecordingDelegate, @unchecked Sendable
{
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "studio.camera")
    private let rendering = DispatchQueue(label: "studio.preview", qos: .userInitiated)
    private let photos = AVCapturePhotoOutput()
    private let movies = AVCaptureMovieFileOutput()
    private let frames = AVCaptureVideoDataOutput()
    private var stream = FaceStream()
    private var recipe = Recipe()
    private var last = -1.0
    private var audio = false
    private var active = true
    var preview: (CGImage) -> Void = { _ in }
    var completion: (Result<Incoming, Error>) -> Void = { _ in }

    static func access(_ type: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: type)
        default: return false
        }
    }

    func set(_ value: Recipe) {
        rendering.async { self.recipe = value }
    }

    func configure(front: Bool, torch: Bool, sound: Bool) async throws {
        guard await Self.access(.video) else { throw StudioError.denied }
        if sound {
            guard await Self.access(.audio) else { throw StudioError.denied }
        }
        try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    try self.setup(front: front, torch: torch, sound: sound)
                    if !self.session.isRunning { self.session.startRunning() }
                    reply.resume()
                } catch { reply.resume(throwing: error) }
            }
        }
    }

    private func setup(front: Bool, torch: Bool, sound: Bool) throws {
        guard active,
            let device = AVCaptureDevice.default(
                .builtInWideAngleCamera, for: .video, position: front ? .front : .back)
        else { throw StudioError.unavailable }
        let camera = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        for input in session.inputs { session.removeInput(input) }
        for output in session.outputs { session.removeOutput(output) }
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        guard session.canAddInput(camera) else { throw StudioError.unavailable }
        session.addInput(camera)
        if sound {
            guard let mic = AVCaptureDevice.default(for: .audio) else { throw StudioError.unavailable }
            let input = try AVCaptureDeviceInput(device: mic)
            guard session.canAddInput(input) else { throw StudioError.unavailable }
            session.addInput(input)
        }
        audio = sound
        frames.alwaysDiscardsLateVideoFrames = true
        frames.setSampleBufferDelegate(self, queue: rendering)
        let outputs: [AVCaptureOutput] = sound ? [movies, frames] : [photos, frames]
        for output in outputs {
            guard session.canAddOutput(output) else { throw StudioError.unavailable }
            session.addOutput(output)
            if let connection = output.connection(with: .video) {
                if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
                if connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = front
                }
            }
        }
        if device.hasTorch {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            device.torchMode = torch ? .on : .off
        }
        rendering.async {
            self.stream = FaceStream()
            self.last = -1
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        let now = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        let warm = ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        guard now - last > (warm ? 0.125 : 0.05), let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
        last = now
        autoreleasepool {
            let input = CIImage(cvPixelBuffer: buffer).limited(warm ? 480 : 860)
            let faces = recipe.get(.skin) == 0 ? [] : (try? stream.detect(input, at: now, stabilize: true)) ?? []
            let image = StudioEngine.render(input, recipe, faces: faces, movie: true)
            if let frame = try? StudioEngine.frame(image) { preview(frame) }
        }
    }

    func snap() {
        queue.async {
            guard self.session.isRunning else {
                self.completion(.failure(StudioError.unavailable))
                return
            }
            if self.audio {
                if self.movies.isRecording {
                    self.movies.stopRecording()
                } else {
                    self.movies.startRecording(to: Scratch.url("mov"), recordingDelegate: self)
                }
            } else {
                self.photos.capturePhoto(
                    with: AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg]), delegate: self)
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?)
    {
        do {
            if let error { throw error }
            guard let data = photo.fileDataRepresentation() else { throw StudioError.media }
            let url = Scratch.url("jpg")
            try data.write(to: url)
            completion(.success(Incoming(url: url, video: false)))
        } catch { completion(.failure(error)) }
    }

    func fileOutput(
        _ output: AVCaptureFileOutput, didFinishRecordingTo url: URL, from connections: [AVCaptureConnection],
        error: Error?
    ) {
        if let error { completion(.failure(error)) } else { completion(.success(Incoming(url: url, video: true))) }
    }

    func stop() {
        queue.async {
            self.active = false
            if self.movies.isRecording { self.movies.stopRecording() }
            self.session.stopRunning()
            self.frames.setSampleBufferDelegate(nil, queue: nil)
            self.rendering.async { self.preview = { _ in } }
            self.completion = { _ in }
        }
    }
}
