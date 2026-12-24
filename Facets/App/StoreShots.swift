#if os(macOS) && DEBUG
import AppKit
import ScreenCaptureKit

/// The Mac's App Store pictures (scripts/store-shots.sh): with FACETS_SHOT=<png to write>
/// the app pictures its own window, at the screen's own sharpness and under every other
/// window. An app may picture its own windows without the Screen Recording permission, so
/// this works over ssh too, on a Mac with a Retina screen.
@MainActor enum StoreShots {
    private static let env = ProcessInfo.processInfo.environment

    /// Runs before any window opens. Only the script's own copy may go on: its own app id,
    /// inside a sandbox of its own and with no iCloud, so the owner's library and settings
    /// are out of its reach. Anything else quits here.
    static func prepare() {
        guard env["FACETS_SHOT"] != nil else { return }
        let id = Bundle.main.bundleIdentifier ?? ""
        let library = LibraryLocation.deviceRoot.resolvingSymlinksInPath().path
        guard id.hasSuffix(".storeshots"), env["APP_SANDBOX_CONTAINER_ID"] == id,
              library.contains("/Library/Containers/\(id)/"), LibraryLocation.current == LibraryLocation.deviceRoot,
              FileManager.default.url(forUbiquityContainerIdentifier: nil) == nil,
              let samples = Bundle.main.resourceURL?.appending(path: "StoreSamples") else {
            quit("not the script's own sandboxed copy (\(id), library \(library))", 3)
        }
        // FACETS_SHOT=clean, the script's last launch: the copy empties its own sandbox, which
        // macOS lets no one else do over ssh.
        if env["FACETS_SHOT"] == "clean" {
            for folder in [URL.documentsDirectory, .cachesDirectory, .applicationSupportDirectory] {
                for item in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: item) }
            }
            UserDefaults.standard.removePersistentDomain(forName: id)
            exit(0)
        }
        // The library is the samples, whatever an earlier run left of them.
        do {
            let files = FileManager.default
            for sample in try files.contentsOfDirectory(at: samples, includingPropertiesForKeys: nil) {
                let place = LibraryLocation.deviceRoot.appending(path: sample.lastPathComponent)
                if !files.fileExists(atPath: place.path) { try files.copyItem(at: sample, to: place) }
            }
        } catch { quit("the samples weren't copied: \(error)", 4) }
        // Only an app with no Dock icon may share another app's full-screen Space.
        NSApplication.shared.setActivationPolicy(.accessory)
        Task { await run() }
    }

    private static let underAll = NSWindow.Level(rawValue: NSWindow.Level.normal.rawValue - 1)

    private static func run() async {
        let end = ContinuousClock.now + .seconds(8)
        while ContinuousClock.now < end {
            NSApp.windows.filter { $0.isVisible && $0.level == .normal && $0.styleMask.contains(.titled) }.forEach(place)
            try? await Task.sleep(for: .milliseconds(50))
        }
        let shown = NSApp.orderedWindows.filter { $0.isVisible && $0.level == underAll }
        guard let window = shown.first(where: { env["FACETS_SHOT_TITLE"] == $0.title }) else {
            quit("no window called \(env["FACETS_SHOT_TITLE"] ?? "?") among \(shown.map(\.title))", 5)
        }
        do {
            guard let target = try await SCShareableContent.currentProcess.windows.first(where: { Int($0.windowID) == window.windowNumber }) else { quit("macOS doesn't list the window", 6) }
            let filter = SCContentFilter(desktopIndependentWindow: target)
            let config = SCStreamConfiguration()
            config.width = Int(window.frame.width * CGFloat(filter.pointPixelScale))
            config.height = Int(window.frame.height * CGFloat(filter.pointPixelScale))
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { quit("no PNG", 7) }
            try png.write(to: URL(filePath: env["FACETS_SHOT"] ?? ""), options: .atomic)
        } catch { quit("capture failed: \(error)", 8) }
        exit(0)
    }

    /// On every Space, or macOS refuses the picture (-3811), but under all other windows, so
    /// it covers nothing and takes no focus. The same size and sidebar on every Mac.
    private static func place(_ window: NSWindow) {
        window.level = underAll
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.orderBack(nil)
        window.setFrame(NSRect(x: 60, y: 60, width: 1180, height: 760), display: true)
        // Not a model's window: its divider is the Info panel's, and moving it opens the panel.
        if window.title == "Library" { splitView(in: window.contentView)?.setPosition(220, ofDividerAt: 0) }
    }

    private static func splitView(in view: NSView?) -> NSSplitView? {
        view as? NSSplitView ?? view?.subviews.lazy.compactMap { splitView(in: $0) }.first
    }

    private static func quit(_ reason: String, _ code: Int32) -> Never {
        if let shot = env["FACETS_SHOT"] { try? reason.write(toFile: shot + ".txt", atomically: true, encoding: .utf8) }
        exit(code)
    }
}
#endif
