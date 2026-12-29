import Foundation
import SwiftUI
import Observation

/// A model file to show, and whether it lives outside the app (opened in place from
/// Files or another app), which means it needs security-scoped access.
struct ModelFileRef: Identifiable, Hashable, Codable {
    let url: URL
    let isExternal: Bool
    /// Goes up when a file that couldn't be opened is sent again, so it's tried again.
    var attempt = 0
    /// Not `attempt`: the Mac saves this with each window, and ones saved before it
    /// existed must still open.
    private enum CodingKeys: CodingKey { case url, isExternal }

    var id: Self { self }
    var name: String { url.deletingPathExtension().lastPathComponent }
    var displayName: String { Format.title(of: url) }
}

extension ModelFileRef {
    /// External unless it's in the library (and not in its Recently Deleted). The
    /// root defaults to the library's, for opens that come before any FileLibrary.
    init(url: URL, libraryRoot: URL = LibraryLocation.current) {
        self.init(url: url, isExternal: !LibraryLocation.contains(url, in: libraryRoot))
    }
}

/// App-wide navigation: the selected tab, and a file another app asked us to open.
@MainActor
@Observable
final class Router {
    enum Tab: Hashable {
        case library, recents, settings, search
        /// A Browse location in the Mac's sidebar.
        case location(UUID)
    }

    var tab: Tab = .library
    /// Shown full screen over everything. The one place a viewer is presented from,
    /// so a file from Files, Spotlight or a Shortcut replaces an open one rather than
    /// meeting a second, competing cover.
    var presented: ModelFileRef?
    /// The zoom source the viewer grows from: a library card, or none for a file
    /// handed over from elsewhere.
    var zoomSource: Namespace.ID?

    /// The last file the viewer couldn't open.
    @ObservationIgnored var failed: ModelFileRef?

    /// Shows a file another app handed over.
    func open(_ url: URL, library: FileLibrary) async {
        guard url.isFileURL else { return }
        let place = await library.place(for: url)
        var file = ModelFileRef(url: place.url, isExternal: place.isExternal)
        // The same address again would change nothing, and leave the error up.
        if let failed, failed.url == file.url { file.attempt = failed.attempt + 1 }
        zoomSource = nil
        presented = file
    }
}

/// A model a Shortcut asked to open, waiting for the window in front to show it.
/// Each window has its own `Router`, so intents can't reach one directly.
@MainActor
@Observable
final class PendingOpen {
    static let shared = PendingOpen()
    var file: ModelFileRef?
}
