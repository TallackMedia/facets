import Foundation
import MeshKit
import Testing

/// Shortcuts said a model saved in metres was 0.1 mm across after the viewer had been
/// told its unit. Both take the choice from here. In defaults of the test's own.
@Suite struct UnitChoicesTests {
    @Test func openingSizeUsesTheChosenUnit() throws {
        let suite = "FacetsTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let geometry = MeshGeometry(positions: [0, 0, 0, 1, 0, 0, 0, 1, 1], indices: nil)
        func size(_ format: ModelFormat, _ key: String) -> SIMD3<Float> {
            let model = Model3D(format: format, parts: [ModelPart(id: 0, name: "Part", geometry: geometry)], objects: [])
            return UnitChoices.openingSize(of: model, fileKey: key, in: defaults)
        }
        let key = UnitChoices.key(for: URL(filePath: "/a/part.stl"), size: 134)
        #expect(size(.stl, key) == SIMD3(1, 1, 1))
        UnitChoices.set(1000, for: key, in: defaults)
        #expect(size(.stl, key) == SIMD3(1000, 1000, 1000))
        #expect(size(.threeMF, key) == SIMD3(1, 1, 1)) // says its own unit
        #expect(size(.stl, UnitChoices.key(for: URL(filePath: "/a/part.stl"), size: 135)) == SIMD3(1, 1, 1))
    }
}
