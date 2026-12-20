import Foundation
import LumeCore

struct Project: Codable, Identifiable {
    var id = UUID()
    var created = Date()
    var video: Bool
    var ext: String
    var history = Timeline()
    static var folder: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Studio", isDirectory: true)
    }
    var folder: URL { Self.folder.appendingPathComponent(id.uuidString, isDirectory: true) }
    var source: URL { folder.appendingPathComponent("source").appendingPathExtension(ext) }
    var metadata: URL { folder.appendingPathComponent("edit.json") }

    func save() throws {
        try JSONEncoder().encode(self).write(to: metadata, options: [.atomic, .completeFileProtection])
    }

    static func create(_ file: Incoming, recipe: Recipe) async throws -> Project {
        let project = Project(video: file.video, ext: file.url.pathExtension, history: Timeline(recipe))
        let manager = FileManager.default
        do {
            try manager.createDirectory(at: project.folder, withIntermediateDirectories: true)
            var directory = project.folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try directory.setResourceValues(values)
            try manager.moveItem(at: file.url, to: project.source)
            try project.save()
            return project
        } catch {
            try? manager.removeItem(at: project.folder)
            throw error
        }
    }

    static func list() async throws -> [Project] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: folder.path) else { return [] }
        let folders = try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        return try folders.filter { UUID(uuidString: $0.lastPathComponent) != nil }.map {
            try JSONDecoder().decode(Project.self, from: Data(contentsOf: $0.appendingPathComponent("edit.json")))
        }.sorted { $0.created > $1.created }
    }
}
