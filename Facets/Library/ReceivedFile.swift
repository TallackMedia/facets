import Foundation

/// A file another app handed over, held open from the moment it arrives. It can be the
/// sender's own file, not a copy, and a sender may delete it as soon as its share sheet
/// closes; what's held open can still be read.
nonisolated final class ReceivedFile: Sendable {
    let url: URL
    private let isScoped: Bool
    private let descriptor: Int32
    private let folder = FileManager.default.temporaryDirectory.appending(path: "Received-\(UUID().uuidString)", directoryHint: .isDirectory)

    /// Only opens it: nothing is read or downloaded, so this is safe on the main thread.
    init(_ url: URL) {
        self.url = url
        isScoped = url.startAccessingSecurityScopedResource() // rule-ok: held until the next file arrives; stopped in deinit
        descriptor = Darwin.open(url.path, O_RDONLY | O_CLOEXEC)
    }

    deinit {
        if descriptor >= 0 { close(descriptor) }
        if isScoped { url.stopAccessingSecurityScopedResource() }
        try? FileManager.default.removeItem(at: folder)
    }

    /// In a temporary folder, so not there for long.
    var isTemporary: Bool { !Set(url.pathComponents).isDisjoint(with: ["tmp", "Caches"]) }

    /// A copy under the same name, there until this is let go; nil if there was
    /// nothing to hold or no room.
    @concurrent func copy() async -> URL? {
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
