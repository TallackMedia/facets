import Foundation
import MeshKit

/// What the user decided about a file's unit, so it's asked once, and so the viewer and
/// Shortcuts give the same size. Keyed by name and size: enough to tell files apart
/// without holding on to them.
enum UnitChoices {
    private static let key = "viewer.unitChoices"

    static func key(for url: URL, size: Int64?) -> String {
        "\(url.lastPathComponent)|\(size ?? -1)"
    }

    /// STL and OBJ don't say their unit; a 3MF does.
    static func applies(to format: ModelFormat) -> Bool {
        [.stl, .asciiSTL, .obj].contains(format)
    }

    /// The scale chosen for a file: 1 for "keep as saved", nil if never asked.
    static func factor(for fileKey: String, in defaults: UserDefaults = .standard) -> Float? {
        (defaults.dictionary(forKey: key)?[fileKey] as? NSNumber)?.floatValue
    }

    static func set(_ factor: Float, for fileKey: String, in defaults: UserDefaults = .standard) {
        var all = defaults.dictionary(forKey: key) ?? [:]
        all[fileKey] = factor
        defaults.set(all, forKey: key)
    }

    /// How large the viewer opens a model: its first plate, in the unit chosen for the file.
    static func openingSize(of model: Model3D, fileKey: String, in defaults: UserDefaults = .standard) -> SIMD3<Float> {
        let size = model.bounds(of: model.visibleParts(plateID: model.plates.first?.id, hidden: [])).size
        return applies(to: model.format) ? size * (factor(for: fileKey, in: defaults) ?? 1) : size
    }
}
