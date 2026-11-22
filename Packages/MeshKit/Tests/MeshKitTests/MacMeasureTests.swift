#if canImport(AppKit)
import AppKit
import Foundation
import Testing
import simd
@testable import MeshKit

/// Reported 22 Nov on the Mac: measuring often ignored a click, the point showed far
/// from where it was clicked, and it slid about as the model turned.
@MainActor @Suite struct MacMeasureTests {
    /// The window holding the canvas; kept here, as a view doesn't keep its window alive.
    private let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.borderless], backing: .buffered, defer: false)

    private func canvas() throws -> ModelCanvasView {
        let canvas = ModelCanvasView()
        canvas.frame = NSRect(x: 0, y: 0, width: 800, height: 600)
        window.contentView = canvas
        canvas.setModel(try ModelLoader.load(binarySTL(cubeTriangles), name: "Cube"))
        canvas.show(.isometric, animated: false)
        return canvas
    }

    /// The marker layer was flipped on top of AppKit's own flip, so dots drew mirrored
    /// top to bottom.
    @Test func markerDrawsUnderTheClick() async throws {
        let canvas = try canvas()
        let click = CGPoint(x: 400, y: 250) // above the middle, so a mirror shows
        let hit = try #require(await canvas.surface(at: click))
        canvas.markers = [hit.point]
        let dots = try #require(canvas.layer?.sublayers?.compactMap { $0 as? CAShapeLayer }.last)
        let box = try #require(dots.path).boundingBox
        // The window's own layer, whose space matches window coordinates.
        let root = try #require(canvas.layer?.superlayer)
        let drawn = root.convert(CGPoint(x: box.midX, y: box.midY), from: dots)
        let clicked = canvas.convert(click, to: nil)
        #expect(hypot(drawn.x - clicked.x, drawn.y - clicked.y) < 1)
    }

    /// A click that wobbles a couple of points is still a click, and doesn't turn the model.
    @Test func wobblyClickStillPicks() async throws {
        let canvas = try canvas()
        canvas.tool = .measure
        var picked = false
        canvas.onSurfaceTap = { _, _ in picked = true }
        let before = canvas.camera
        let at = canvas.convert(CGPoint(x: 400, y: 300), to: nil)
        func event(_ type: NSEvent.EventType, _ dx: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: NSPoint(x: at.x + dx, y: at.y), modifierFlags: [], timestamp: 0,
                               windowNumber: canvas.window!.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        canvas.mouseDown(with: event(.leftMouseDown, 0))
        canvas.mouseDragged(with: event(.leftMouseDragged, 2))
        canvas.mouseUp(with: event(.leftMouseUp, 2))
        #expect(canvas.camera == before)
        try await Task.sleep(for: .seconds(NSEvent.doubleClickInterval + 0.5))
        #expect(picked)
    }
}
#endif
