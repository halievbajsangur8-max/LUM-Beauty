import CoreImage
import LumeCore
import Photos

enum Output {
    static func photo(_ url: URL, recipe: Recipe, full: Bool) async throws -> URL {
        guard let source = CIImage(contentsOf: url, options: [.applyOrientationProperty: true])?.aligned
        else { throw StudioError.media }
        let image = full ? source : source.limited(2048)
        let faces = recipe.faces.isEmpty ? [] : try Portrait.find(image)
        try Task.checkCancellation()
        let result = StudioEngine.render(image, recipe, faces: faces)
        let destination = Scratch.url("jpg")
        try StudioEngine.context.writeJPEGRepresentation(
            of: result, to: destination,
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, options: [:])
        return destination
    }

    static func save(_ url: URL, video: Bool) async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Task.checkCancellation()
        let access = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard access == .authorized || access == .limited else { throw StudioError.denied }
        try Task.checkCancellation()
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: video ? .video : .photo, fileURL: url, options: nil)
        }
    }
}
