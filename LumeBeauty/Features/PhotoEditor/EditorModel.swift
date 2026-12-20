import AVFoundation
import CoreImage
import LumeCore
import SwiftUI

@MainActor
final class EditorModel: ObservableObject {
    @Published var history: Timeline
    @Published var original: CGImage?
    @Published var processed: CGImage?
    @Published var portraits: [Portrait] = []
    @Published var thumbnails: [String: CGImage] = [:]
    @Published var player: AVPlayer?
    @Published var duration = 0.0
    @Published var message: String?
    @Published var progress: Double?
    @Published var options = Movie.Options()
    @Published var comparing = false
    private var exportJob: Task<Void, Never>?
    let project: Project

    init(_ project: Project) {
        self.project = project
        history = project.history
    }

    var ready: Bool { project.video ? player != nil : processed != nil }

    func update(_ change: (inout Recipe) -> Void) {
        var next = history
        change(&next.current)
        next.commit(history.current)
        history = next
        save()
    }

    @discardableResult func save() -> Bool {
        var item = project
        item.history = history
        do {
            try item.save()
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }

    func load() async {
        do {
            if project.video {
                duration = try await Movie.duration(project.source)
                let item = AVPlayerItem(url: project.source)
                player = AVPlayer(playerItem: item)
            } else {
                let (image, faces) = try await Self.decode(project.source)
                original = image
                portraits = faces
            }
            await render()
            if let original {
                for look in Look.all {
                    try Task.checkCancellation()
                    thumbnails[look.name] = try await Self.thumbnail(original, look)
                }
            }
        } catch is CancellationError {} catch { message = error.localizedDescription }
    }

    nonisolated static func decode(_ url: URL) async throws -> (CGImage, [Portrait]) {
        let photo = try LumeCore.Preview.decode(Data(contentsOf: url, options: .mappedIfSafe))
        return (photo, try Portrait.find(CIImage(cgImage: photo)))
    }

    nonisolated static func thumbnail(_ source: CGImage, _ look: Look) async throws -> CGImage {
        let image = CIImage(cgImage: source).limited(144)
        return try StudioEngine.frame(StudioEngine.color(image, look.values))
    }

    nonisolated static func draw(_ input: CGImage, _ recipe: Recipe, _ faces: [Portrait]) async throws -> CGImage {
        try Task.checkCancellation()
        return try StudioEngine.frame(StudioEngine.render(CIImage(cgImage: input), recipe, faces: faces))
    }

    func render() async {
        let recipe = history.current
        do {
            if let original {
                let result = try await Self.draw(original, recipe, portraits)
                try Task.checkCancellation()
                if recipe == history.current { processed = result }
            } else if let item = player?.currentItem {
                item.videoComposition = comparing ? nil : Movie.composition(item.asset, recipe, seconds: duration)
                let time = item.currentTime()
                let start = CMTime(seconds: duration * recipe.start, preferredTimescale: 600)
                let end = CMTime(seconds: duration * recipe.end, preferredTimescale: 600)
                item.forwardPlaybackEndTime = end
                item.reversePlaybackEndTime = start
                _ = await player?.seek(
                    to: time < start || time >= end ? start : time, toleranceBefore: .zero, toleranceAfter: .zero)
            }
        } catch is CancellationError {} catch { message = error.localizedDescription }
    }

    func export() {
        guard progress == nil else { return }
        player?.pause()
        progress = 0
        let recipe = history.current
        exportJob = Task {
            defer { progress = nil }
            do {
                let url: URL
                if project.video {
                    url = try await Movie.export(project.source, recipe: recipe, options: options) {
                        [weak self] value in
                        self?.progress = value
                    }
                } else {
                    url = try await Output.photo(project.source, recipe: recipe, full: options.edge > 720)
                }
                try await Output.save(url, video: project.video)
                message = String(localized: "Saved to Photos")
            } catch is CancellationError {} catch { message = error.localizedDescription }
        }
    }

    func cancel() { exportJob?.cancel() }
}
