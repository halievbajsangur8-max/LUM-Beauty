import LumeCore
import PhotosUI
import SwiftUI

@MainActor
final class ImportModel: ObservableObject {
    @Published var photos: [PhotosPickerItem] = []
    @Published var movie: PhotosPickerItem?
    @Published var quick: PhotosPickerItem?
    @Published var batch: [PhotosPickerItem] = []
    @Published var progress = 0
    @Published var style = Recipe()
    var job: Task<Void, Never>?

    func open(_ library: Library, premium: Bool) {
        guard !library.busy else { return }
        let multiple = !batch.isEmpty
        let auto = quick != nil
        let items = multiple ? batch : photos + [quick, movie].compactMap { $0 }
        guard !items.isEmpty else { return }
        let initial = style
        photos = []
        quick = nil
        movie = nil
        batch = []
        style = Recipe()
        library.busy = true
        progress = 0
        job = Task {
            defer { library.busy = false }
            do {
                for item in items {
                    try Task.checkCancellation()
                    guard let file = try await item.loadTransferable(type: Incoming.self) else {
                        throw StudioError.media
                    }
                    defer { try? FileManager.default.removeItem(at: file.url) }
                    try Task.checkCancellation()
                    var edit = initial
                    if auto || (multiple && edit == Recipe()) {
                        edit.set(.skin, 25)
                        edit.set(.tone, 14)
                        edit.set(.sharp, 15)
                        edit.enhanced = premium
                    }
                    if multiple {
                        guard premium else { throw StudioError.premium }
                        let result = try await Output.photo(file.url, recipe: edit, full: true)
                        try await Output.save(result, video: false)
                        progress += 1
                    } else {
                        await library.add(file, recipe: edit)
                    }
                }
                if multiple { library.error = String(localized: "Saved to Photos") }
            } catch is CancellationError {} catch { library.error = error.localizedDescription }
        }
    }
}
