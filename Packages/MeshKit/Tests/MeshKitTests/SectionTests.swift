import CoreGraphics
import Foundation
import Testing
@testable import MeshKit

/// The cross-section view.
struct SectionTests {
    /// A box between two sloping faces, outward faces counter-clockwise. Each of those is
    /// split into `n` by `n` squares, so two boxes that touch share a face but no triangles,
    /// and their depths round differently, as in a real file.
    private func box(from low: Float, to high: Float, split n: Int) -> MeshGeometry {
        var p: [Float] = []
        func corner(_ i: Int, _ j: Int, _ z: Float) -> [Float] {
            let x = Float(i) / Float(n) * 20 - 9.7, y = Float(j) / Float(n) * 20 - 8.9
            return [x, y, z + 0.13 * x + 0.07 * y]
        }
        func quad(_ a: [Float], _ b: [Float], _ c: [Float], _ d: [Float]) { p += a + b + c + a + c + d }
        for i in 0..<n {
            for j in 0..<n {
                quad(corner(i, j, high), corner(i + 1, j, high), corner(i + 1, j + 1, high), corner(i, j + 1, high))
                quad(corner(i, j + 1, low), corner(i + 1, j + 1, low), corner(i + 1, j, low), corner(i, j, low))
            }
        }
        for (a, b) in [((0, 0), (n, 0)), ((n, 0), (n, n)), ((n, n), (0, n)), ((0, n), (0, 0))] {
            quad(corner(a.0, a.1, low), corner(b.0, b.1, low), corner(b.0, b.1, high), corner(a.0, a.1, high))
        }
        return MeshGeometry(positions: p)
    }

    /// Streaks seen on the Benchy, 24 Dec 2026: solids that touch have two faces in the
    /// same place, one facing in and one out, and a cut that opens the upper one showed
    /// both, pixel by pixel. The shared face must be one even colour.
    @Test func touchingSolidsShareACleanFace() throws {
        let snapshotter = try #require(ModelSnapshotter())
        let parts = [ModelPart(id: 0, name: "", geometry: box(from: 0, to: 7.3, split: 7)), ModelPart(id: 1, name: "", geometry: box(from: 7.3, to: 20, split: 11))]
        // Drawn in either order, seen at a slant and nearly face-on.
        for (order, pitch) in [(parts, 1.2), (parts.reversed(), 1.2), (parts, 1.5), (parts.reversed(), 1.5)] as [([ModelPart], Float)] {
            var appearance = RenderAppearance()
            appearance.sectionHeight = 12
            let model = Model3D(format: .stl, parts: order, objects: [])
            let image = try #require(snapshotter.image(of: model, pixelSize: 256, appearance: appearance, yaw: 0.6, pitch: pitch))
            let data = try #require(image.dataProvider?.data as Data?)
            // The middle of the picture is the shared face, well clear of the walls.
            var greens = Set<UInt8>()
            for y in 108..<148 { for x in 108..<148 { greens.insert(data[y * image.bytesPerRow + x * 4 + 1]) } }
            let low = try #require(greens.min()), high = try #require(greens.max())
            #expect(high - low < 12, "the shared face runs from \(low) to \(high)")
        }
    }

    /// iPhone Duo, 24 Dec 2026: bars down the trailing side and a chip at the top. The
    /// model moves into what's left, and nothing moves when nothing is covered.
    @Test func coveredEdgesMoveTheModel() {
        let none = SceneRenderer.framing(obscured: .zero)
        #expect(none.scale == 1 && none.offset == .zero)
        let duo = SceneRenderer.framing(obscured: SIMD3(0.16, 0, 0.1))
        // Its half-width from its centre (y up, -1 to 1) stays inside the uncovered part.
        #expect(abs(duo.offset.x + duo.scale - (1 - 2 * 0.16)) < 1e-5)
        // The same bars on the other side mirror it.
        let mirrored = SceneRenderer.framing(obscured: SIMD3(-0.16, 0, 0.1))
        #expect(mirrored.scale == duo.scale && mirrored.offset.x == -duo.offset.x)
        #expect(abs(duo.offset.y + duo.scale) <= 1 - 0.1 * 2 + 1e-5)
    }
}
