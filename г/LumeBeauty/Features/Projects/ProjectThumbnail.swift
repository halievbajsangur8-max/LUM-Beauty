import AVFoundation
import LumeCore
import SwiftUI

struct ProjectThumbnail: View {
    let project: Project
    @State private var preview: CGImage?

    var body: some View {
        ZStack {
            if let preview {
                Image(decorative: preview, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: project.video ? "film" : "photo")
            }
        }.frame(width: 58, height: 66).clipShape(RoundedRectangle(cornerRadius: 12))
            .task(id: project.id) { preview = try? await Self.make(project) }
    }

    nonisolated static func make(_ project: Project) async throws -> CGImage {
        if project.video {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: project.source))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 180, height: 180)
            return try await generator.image(at: .zero).image
        }
        return try LumeCore.Preview.decode(Data(contentsOf: project.source, options: .mappedIfSafe), limit: 180)
    }
}
