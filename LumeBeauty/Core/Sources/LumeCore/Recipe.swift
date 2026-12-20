import Foundation

public enum Tool: String, Codable, CaseIterable, Sendable {
    case brightness = "Brightness"
    case contrast = "Contrast"
    case exposure = "Exposure"
    case saturation = "Saturation"
    case vibrance = "Vibrance"
    case highlights = "Highlights"
    case shadows = "Shadows"
    case warmth = "Temperature"
    case tint = "Tint"
    case sharp = "Sharpness"
    case clarity = "Clarity"
    case grain = "Grain"
    case vignette = "Vignette"
    case noise = "Noise reduction"
    case skin = "Skin"
    case texture = "Natural texture"
    case tone = "Tone"
    case shine = "Shine"
    case eyes = "Eyes"
    case circles = "Dark circles"
    case teeth = "Teeth"
    case lips = "Lip color"
    case blush = "Blush"
    case nose = "Nose"
    case eyeSize = "Eye size"
    case lipSize = "Lip size"
    case jaw = "Jawline"
    case spot = "Spot repair"

    public var local: Bool { Self.faceTools.contains(self) }
    public static let faceTools: [Tool] = [
        .skin, .texture, .tone, .shine, .eyes, .circles, .teeth, .lips, .blush, .nose, .eyeSize, .lipSize, .jaw,
    ]
    public var premium: Bool { local && self != .skin && self != .tone }
    public var signed: Bool {
        [.brightness, .contrast, .exposure, .saturation, .vibrance, .warmth, .tint].contains(self)
    }
}

public struct Look: Sendable, Identifiable {
    public let name: String
    public let group: String
    public let values: [Tool: Double]
    public var id: String { name }
    public var premium: Bool { group != "Natural" && group != "Glow" }
    public static let all: [Look] = {
        let groups = ["Natural", "Glow", "Luxury", "Cinema", "Portrait", "Vintage", "Soft", "Black & White"]
        let names = [
            "Dew", "Birch", "Oat", "Flax", "Halo", "Lily", "Honey", "Aura",
            "Sable", "Silk", "Opal", "Caviar", "Dusk", "Vista", "Noir Bleu", "Lagoon",
            "Muse", "Peony", "Nude", "Cashmere", "Sepia", "Polaroid", "Clay", "Amber",
            "Veil", "Cloud", "Mist", "Powder", "Ink", "Graphite", "Pearl", "Silver",
        ]
        // warmth, tint, saturation, contrast, exposure, shadows, grain, vignette
        let rows: [[Double]] = [
            [5, 0, 9, 6, 5, 12, 0, 0], [-12, -5, -9, 12, 3, 6, 0, 0], [20, 5, -12, 4, 8, 18, 0, 0],
            [11, -6, 5, -8, 2, 12, 0, 8],
            [17, 4, 12, -10, 16, 26, 0, 0], [-6, 14, -5, -13, 19, 19, 0, 0], [36, 1, 16, 9, 8, 28, 0, 10],
            [4, 21, 6, -6, 13, 35, 0, 0],
            [29, 6, -18, 36, -8, 12, 4, 41], [15, 11, -14, 17, 8, 4, 0, 15], [-21, 12, -17, 19, 8, 22, 0, 17],
            [-6, 0, -31, 47, -14, 3, 8, 54],
            [-28, 17, -23, 34, -13, 18, 10, 35], [0, -19, 23, 37, 2, 9, 3, 8], [-46, 7, -46, 42, -19, 24, 10, 45],
            [-35, -26, 14, 24, 0, 28, 0, 16],
            [10, 10, -4, 10, 8, 21, 0, 12], [12, 28, 6, 3, 6, 14, 0, 10], [25, 4, -21, 6, 5, 32, 0, 0],
            [-8, 8, -14, 16, 3, 38, 0, 21],
            [58, 8, -64, 23, -6, 34, 32, 26], [19, -22, -19, -16, 11, 26, 43, 17],
            [37, 25, -24, 24, -3, 25, 26, 33], [62, -8, 13, 30, -5, 18, 22, 21],
            [8, 6, -11, -24, 10, 28, 0, 0], [-14, 0, -20, -22, 14, 35, 0, 0], [-23, -12, -29, -14, 6, 43, 7, 10],
            [13, 21, -24, -20, 9, 32, 5, 0],
            [0, 0, -100, 62, -8, 0, 14, 34], [0, 0, -100, 26, -9, 32, 35, 12], [0, 0, -100, -12, 17, 36, 0, 0],
            [0, 0, -100, 28, 5, 16, 0, 0],
        ]
        let keys: [Tool] = [.warmth, .tint, .saturation, .contrast, .exposure, .shadows, .grain, .vignette]
        return names.indices.map { i in
            Look(
                name: names[i], group: groups[i / 4], values: Dictionary(uniqueKeysWithValues: zip(keys, rows[i])))
        }
    }()
}

public struct Recipe: Codable, Equatable, Sendable {
    public var values: [Tool: Double] = [:]
    public var faces: [Int: [Tool: Double]] = [:]
    public var look = ""
    public var strength = 80.0
    public var turns = 0
    public var mirror = false
    public var aspect = 0.0
    public var points: [CGPoint] = []
    public var start = 0.0
    public var end = 1.0
    public var from = 0.0
    public var to = 1.0
    public var lock = false
    public var enhanced = false
    public init() {}

    public var needsPremium: Bool {
        lock || enhanced || faces.keys.contains(where: { $0 > 0 })
            || faces.values.contains { map in map.contains { $0.key.premium && $0.value != 0 } }
            || Look.all.contains { $0.name == look && $0.premium }
    }

    public mutating func set(_ tool: Tool, _ value: Double, face: Int = 0) {
        let v = min(100, max(tool.signed ? -100 : 0, value))
        if tool.local { faces[face, default: [:]][tool] = v } else { values[tool] = v }
    }

    public func get(_ tool: Tool, face: Int = 0) -> Double {
        tool.local ? faces[face]?[tool] ?? 0 : values[tool] ?? 0
    }

    public var style: Recipe {
        var copy = Recipe()
        copy.look = look
        copy.strength = strength
        copy.values = values
        copy.values[.spot] = nil
        copy.faces[0] = faces[0]
        copy.enhanced = enhanced
        return copy
    }

    public mutating func apply(_ style: Recipe) {
        let copy = style.style
        let spot = values[.spot]
        values = copy.values
        values[.spot] = spot
        faces[0] = copy.faces[0]
        look = copy.look
        strength = copy.strength
        enhanced = copy.enhanced
    }
}

public struct Timeline: Codable, Sendable {
    public private(set) var past: [Recipe] = []
    public private(set) var future: [Recipe] = []
    public var current: Recipe
    public init(_ recipe: Recipe = Recipe()) { current = recipe }
    public mutating func commit(_ prior: Recipe) {
        guard prior != current else { return }
        past = Array(past.suffix(39)) + [prior]
        future.removeAll()
    }
    public mutating func undo() {
        guard let last = past.popLast() else { return }
        future.append(current)
        current = last
    }
    public mutating func redo() {
        guard let next = future.popLast() else { return }
        past.append(current)
        current = next
    }
}
