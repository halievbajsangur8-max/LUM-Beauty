import CoreTransferable
import LumeCore
import Photos
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct Incoming: Transferable {
    let url: URL
    let video: Bool

    static func copy(_ source: URL, video: Bool) throws -> Incoming {
        let target = Scratch.url(source.pathExtension)
        try FileManager.default.copyItem(at: source, to: target)
        return Incoming(url: target, video: video)
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { try copy($0.file, video: true) }
        FileRepresentation(importedContentType: .image) { try copy($0.file, video: false) }
    }
}

enum Scratch {
    static let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
        "Studio", isDirectory: true)
    static func url(_ ext: String) -> URL {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
    }
    static func clean() throws {
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
    }
}

@MainActor
final class Library: ObservableObject {
    @Published var projects: [Project] = []
    @Published var current: Project?
    @Published var error: String?
    @Published var busy = false
    @Published var favorites = Set(UserDefaults.standard.stringArray(forKey: "stars") ?? []) {
        didSet { UserDefaults.standard.set(Array(favorites), forKey: "stars") }
    }
    @Published var profiles: [String: Recipe] =
        (try? JSONDecoder().decode(
            [String: Recipe].self,
            from: UserDefaults.standard.data(forKey: "profiles") ?? Data())) ?? [:]
    {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(profiles), forKey: "profiles") }
    }

    func reload() async {
        do { projects = try await Project.list() } catch { self.error = error.localizedDescription }
    }

    func add(_ file: Incoming, recipe: Recipe = Recipe()) async {
        do {
            let item = try await Project.create(file, recipe: recipe)
            projects.insert(item, at: 0)
            current = item
        } catch { self.error = error.localizedDescription }
    }

    func remove(_ item: Project) {
        do {
            try FileManager.default.removeItem(at: item.folder)
            projects.removeAll { $0.id == item.id }
        } catch { self.error = error.localizedDescription }
    }

    func star(_ name: String) {
        if favorites.contains(name) { favorites.remove(name) } else { favorites.insert(name) }
    }
}
