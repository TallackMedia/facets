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

    private func click(_ canvas: ModelCanvasView, at point: CGPoint, count: Int = 1, wobble: CGFloat = 0) {
        let at = canvas.convert(point, to: nil)
        func event(_ type: NSEvent.EventType, _ dx: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: NSPoint(x: at.x + dx, y: at.y), modifierFlags: [], timestamp: 0,
                               windowNumber: canvas.window!.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1)!
        }
        canvas.mouseDown(with: event(.leftMouseDown, 0))
        if wobble > 0 { canvas.mouseDragged(with: event(.leftMouseDragged, wobble)) }
        canvas.mouseUp(with: event(.leftMouseUp, wobble))
    }

    /// Waits for picks to come back (they run off the main thread), well under a click's interval.
    private func picks(_ count: () -> Int, reach target: Int) async throws -> Bool {
        for _ in 0..<50 where count() < target { try await Task.sleep(for: .milliseconds(10)) }
        return count() == target
    }

    /// A click that wobbles a couple of points is still a click, and doesn't turn the model.
    @Test func wobblyClickStillPicks() async throws {
        let canvas = try canvas()
        canvas.tool = .measure
        var picked = 0
        canvas.onSurfaceTap = { _, _ in picked += 1 }
        let before = canvas.camera
        click(canvas, at: CGPoint(x: 400, y: 300), wobble: 2)
        #expect(canvas.camera == before)
        #expect(try await picks({ picked }, reach: 1))
    }

    /// Clicks used to wait out the double-click interval, and a second click in that
    /// time cancelled the first. Now each picks at once, in order; with a tool open a
    /// double-click is two tool clicks, not a fit.
    @Test func quickClicksEachPick() async throws {
        let canvas = try canvas()
        canvas.tool = .measure
        var points: [SIMD3<Float>] = []
        canvas.onSurfaceTap = { _, point in points.append(point) }
        let before = canvas.camera
        click(canvas, at: CGPoint(x: 380, y: 280))
        click(canvas, at: CGPoint(x: 420, y: 320))
        #expect(try await picks({ points.count }, reach: 2))
        click(canvas, at: CGPoint(x: 420, y: 320), count: 2)
        #expect(try await picks({ points.count }, reach: 3))
        #expect(canvas.camera == before)
        #expect(points[0] != points[1])
    }

    /// A pick can wait behind another on a big model; turning the view meanwhile moved the
    /// point to whatever had come under the click.
    @Test func turningAfterAClickKeepsItsPoint() async throws {
        let canvas = try canvas()
        canvas.tool = .measure
        var points: [SIMD3<Float>] = []
        canvas.onSurfaceTap = { _, point in points.append(point) }
        let spot = CGPoint(x: 420, y: 320)
        click(canvas, at: spot)
        #expect(try await picks({ points.count }, reach: 1))
        click(canvas, at: spot)
        canvas.show(.back, animated: false) // before the pick has begun
        #expect(try await picks({ points.count }, reach: 2))
        #expect(points[0] == points[1])
    }

    /// A click off the model used to do nothing at all; now it says it missed (22 Nov).
    @Test func clickOffTheModelReportsAMiss() async throws {
        let canvas = try canvas()
        canvas.tool = .measure
        var picked = 0, missed = 0
        canvas.onSurfaceTap = { _, _ in picked += 1 }
        canvas.onSurfaceMiss = { missed += 1 }
        click(canvas, at: CGPoint(x: 10, y: 10))
        #expect(try await picks({ missed }, reach: 1))
        #expect(picked == 0)
    }
}
#endif
