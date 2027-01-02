import Foundation

/// A file another app handed over, held open from the moment it arrives. It can be the
/// sender's own file, not a copy, and a sender may delete it as soon as its share sheet
/// closes; what's held open can still be read.
nonisolated final class ReceivedFile: Sendable {
    let url: URL
    private let isScoped: Bool
    private let descriptor: Task<Int32, Never>
    private static let prefix = "Received-"
    private let folder = FileManager.default.temporaryDirectory.appending(path: prefix + UUID().uuidString, directoryHint: .isDirectory)

    /// Opened off the main thread: one only in iCloud or on a server may take a while.
    init(_ url: URL) {
        self.url = url
        isScoped = url.startAccessingSecurityScopedResource() // rule-ok: held until the next file arrives; stopped in deinit
        descriptor = Task.detached(priority: .userInitiated) { Darwin.open(url.path, O_RDONLY | O_CLOEXEC) }
    }

    deinit {
        Task.detached { [descriptor, isScoped, url] in
            let descriptor = await descriptor.value
            if descriptor >= 0 { close(descriptor) }
            if isScoped { url.stopAccessingSecurityScopedResource() }
        }
        try? FileManager.default.removeItem(at: folder)
    }

    /// Copies left by a launch that was ended with one showing.
    static func removeLeftovers() {
        let folder = FileManager.default.temporaryDirectory
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where name.hasPrefix(prefix) {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }

    /// Whether it's one of these copies, which don't last.
    static func isCopy(_ url: URL) -> Bool { url.deletingLastPathComponent().lastPathComponent.hasPrefix(prefix) }

    /// In an app's temporary folder, so not there for long. (Someone's own folder can
    /// be called "tmp" too.)
    var isTemporary: Bool { url.path.contains(/\/Containers\/(Data|Shared)\/\w+\/[^\/]+\/(tmp|Library\/Caches)\//) }

    /// A copy under the same name, there until this is let go; nil if there was
    /// nothing to hold or no room.
    @concurrent func copy() async -> URL? {
        let descriptor = await descriptor.value
        guard descriptor >= 0 else { return nil }
        let copy = folder.appending(path: url.lastPathComponent)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let output = Darwin.open(copy.path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0o600)
        guard output >= 0 else { return nil }
        defer { close(output) }
        lseek(descriptor, 0, SEEK_SET)
        guard fcopyfile(descriptor, output, nil, copyfile_flags_t(COPYFILE_DATA)) == 0 else { return nil }
        return copy
    }
}
