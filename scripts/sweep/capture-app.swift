// capture-app <pid> <window id> <out.png>: the app's windows composited over nothing
// else, cropped to the given window: a window with its sheet, which `screencapture -l`
// can't take (a sheet is a window of its own, and capturing it alone fails).
import CoreGraphics
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 4, let pid = Int32(args[1]), let windowID = UInt32(args[2]) else {
    print("usage: capture-app <pid> <window id> <out.png>"); exit(2)
}
let out = URL(fileURLWithPath: args[3])

Task {
    do {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let app = content.applications.first(where: { $0.processID == pid }),
              let window = content.windows.first(where: { $0.windowID == windowID }),
              let display = content.displays.first(where: { $0.frame.intersects(window.frame) }) ?? content.displays.first else {
            print("capture-app: app, window or display not found"); exit(1)
        }
        let filter = SCContentFilter(display: display, including: [app], exceptingWindows: [])
        let configuration = SCStreamConfiguration()
        let scale = CGFloat(filter.pointPixelScale)
        // The window's frame, relative to its display.
        let rect = window.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        configuration.sourceRect = rect
        configuration.width = Int(rect.width * scale)
        configuration.height = Int(rect.height * scale)
        configuration.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        guard let destination = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil) else { exit(1) }
        CGImageDestinationAddImage(destination, image, nil)
        exit(CGImageDestinationFinalize(destination) ? 0 : 1)
    } catch {
        print("capture-app: \(error.localizedDescription)"); exit(1)
    }
}
dispatchMain()
