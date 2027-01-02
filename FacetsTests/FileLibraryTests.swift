import Foundation
import Testing

/// Renames, deletes and restores on a temporary library. As an iCloud-kind library,
/// so Recently Deleted lives inside it rather than in Application Support.
@MainActor @Suite final class FileLibraryTests {
    let root: URL
    let library: FileLibrary

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "FacetsTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        library = FileLibrary(root: root, location: .iCloud)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    @discardableResult
    private func file(_ name: String, in folder: URL? = nil) throws -> LibraryItem {
        let url = (folder ?? root).appending(path: name)
        try Data("solid x\nendsolid x\n".utf8).write(to: url)
        return LibraryItem(url: url, isFolder: false, size: nil, modified: nil, childCount: nil)
    }

    private func listed() -> [String] {
        FileLibrary.scan(root, sort: .name, root: root).map(\.url.lastPathComponent).sorted()
    }

    /// Recents kept the old path, so a renamed or moved model vanished from it.
    @Test func renamesAndMovesAreReported() throws {
        var told: [[String]] = []
        library.onRelocate = { told.append([$0, $1]) }
        let parts = LibraryItem(url: try library.createFolder(in: root, named: "Parts"), isFolder: true, size: nil, modified: nil, childCount: nil)
        try library.rename(try file("a.stl"), to: "b")
        try library.rename(LibraryItem(url: root.appending(path: "b.stl"), isFolder: false, size: nil, modified: nil, childCount: nil), to: "B")
        try file("c.stl", in: parts.url)
        // The second can't go; the first already has, and is still reported.
        #expect(throws: (any Error).self) { try library.move([try file("c.stl"), parts], to: parts.url) }
        try library.rename(parts, to: "Bits")
        #expect(told == [["a.stl", "b.stl"], ["b.stl", "B.stl"], ["c.stl", "Parts/c 2.stl"], ["Parts", "Bits"]])
    }

    @Test func pathsFollowTheirFolder() {
        func after(_ path: String) -> String? { LibraryLocation.path(path, after: "Parts", became: "Old/Bits") }
        #expect(after("Parts") == "Old/Bits")
        #expect(after("Parts/a/b.stl") == "Old/Bits/a/b.stl")
        #expect(after("Parts 2/b.stl") == nil)
        #expect(after("a/Parts") == nil)
    }

    /// Two quick taps on Save to Library made two copies.
    @Test func savingTwiceAtOnceCopiesOnce() async throws {
        let outside = FileManager.default.temporaryDirectory.appending(path: "FacetsTests-\(UUID().uuidString).stl")
        try Data("solid x\nendsolid x\n".utf8).write(to: outside)
        defer { try? FileManager.default.removeItem(at: outside) }
        async let first = library.saveCopy(of: outside)
        async let second = library.saveCopy(of: outside)
        let names = try await [first, second]
        #expect(names.compactMap(\.self).count == 1)
        #expect(listed().count == 1)
        #expect(library.saving.isEmpty)
        // Later on, on purpose, is another copy; a failure can be tried again.
        #expect(try await library.saveCopy(of: outside) != nil)
        await #expect(throws: (any Error).self) { try await library.saveCopy(of: root.appending(path: "gone.stl")) }
        #expect(library.saving.isEmpty)
    }

    @Test func renameNeverHidesTheFile() throws {
        try library.rename(try file("a.stl"), to: "..old")
        #expect(listed() == ["old.stl"])
    }

    @Test func folderNamedInboxAtTheTopStaysListed() throws {
        let folder = try library.createFolder(in: root, named: "Parts")
        try library.rename(LibraryItem(url: folder, isFolder: true, size: nil, modified: nil, childCount: nil), to: "Inbox")
        #expect(listed() == ["Inbox 2"])
    }

    @Test func capitalsOnlyRenameLeavesNothingBehind() throws {
        let renamed = try library.rename(try file("bracket.stl"), to: "Bracket")
        #expect(renamed.lastPathComponent == "Bracket.stl")
        let names = try FileManager.default.contentsOfDirectory(atPath: root.path)
        #expect(names == ["Bracket.stl"])
    }

    @Test func deleteSkipsWhatsGoneAndKeepsUndo() async throws {
        let present = try file("a.stl")
        let gone = LibraryItem(url: root.appending(path: "gone.stl"), isFolder: false, size: nil, modified: nil, childCount: nil)
        let deleted = try library.delete([gone, present])
        #expect(deleted.count == 1)
        // No empty slot left for the one that failed.
        let slots = try FileManager.default.contentsOfDirectory(atPath: root.appending(path: ".recently-deleted").path)
        #expect(slots.count == 1)
        #expect(await library.recentlyDeleted().map(\.name) == ["a"])
        try library.restore(deleted)
        #expect(listed() == ["a.stl"])
    }

    @Test func moveThatFailsPartWayStillRefreshesTheList() throws {
        let parts = try library.createFolder(in: root, named: "Parts")
        let folder = LibraryItem(url: parts, isFolder: true, size: nil, modified: nil, childCount: nil)
        let before = library.revision
        // The model moves; the folder can't go inside itself, so the move throws.
        #expect(throws: (any Error).self) { try library.move([try file("a.stl"), folder], to: parts) }
        #expect(FileManager.default.fileExists(atPath: parts.appending(path: "a.stl").path))
        #expect(library.revision > before)
    }

    @Test func restoreSkipsWhatFailsAndKeepsGoing() async throws {
        let deleted = try library.delete([try file("a.stl"), try file("b.stl")])
        // A read-only slot can't give up its file, so "a" fails first.
        let stuck = try #require(deleted.first { $0.name == "a" }).stored.deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: stuck.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stuck.path) }
        let before = library.revision
        let restored = try library.restore(deleted)
        #expect(restored.map(\.lastPathComponent) == ["b.stl"])
        #expect(library.revision > before)
        #expect(listed() == ["b.stl"])
        // The one that failed is still there to restore, note and all.
        #expect(await library.recentlyDeleted().map(\.name) == ["a"])
    }

    @Test func restoreOfNothingThatWorksThrows() throws {
        let deleted = try library.delete([try file("a.stl")])
        let slot = deleted[0].stored.deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: slot.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: slot.path) }
        #expect(throws: (any Error).self) { try library.restore(deleted) }
    }

    @Test func deleteOfNothingThatExistsThrows() {
        let gone = LibraryItem(url: root.appending(path: "gone.stl"), isFolder: false, size: nil, modified: nil, childCount: nil)
        #expect(throws: (any Error).self) { try library.delete([gone]) }
    }

    /// What iCloud leaves for a file that isn't downloaded: a small property list
    /// that keeps the real file's size.
    private func placeholder(for name: String, size: Int64, in folder: URL? = nil) throws {
        let plist = try PropertyListSerialization.data(fromPropertyList: ["NSURLFileSizeKey": size], format: .binary, options: 0)
        try plist.write(to: ICloudFile.placeholderURL(for: (folder ?? root).appending(path: name)))
    }

    @Test func scanListsPlaceholdersByTheirRealNamesAndSizes() throws {
        _ = try file("here.stl")
        try placeholder(for: "cloud.3mf", size: 42_000_000)
        try Data().write(to: root.appending(path: ".DS_Store"))
        try Data().write(to: root.appending(path: "notes.txt"))
        let items = FileLibrary.scan(root, sort: .name, root: root)
        #expect(items.map(\.url.lastPathComponent) == ["cloud.3mf", "here.stl"])
        let cloud = try #require(items.first)
        #expect(cloud.url == root.appending(path: "cloud.3mf"))
        #expect(cloud.size == 42_000_000)
        #expect(!cloud.isDownloaded)
        #expect(items[1].isDownloaded)
    }

    @Test func scanSkipsInboxOnlyAtTheTop() throws {
        try library.createFolder(in: root, named: "Inbox")
        try library.createFolder(in: root, named: "Parts")
        #expect(FileLibrary.scan(root, sort: .name, root: root).map(\.url.lastPathComponent) == ["Parts"])
        let nested = try library.createFolder(in: root.appending(path: "Parts"), named: "Inbox")
        #expect(FileLibrary.scan(nested.deletingLastPathComponent(), sort: .name, root: root).map(\.url.lastPathComponent) == ["Inbox"])
    }

    @Test func scanSortsFoldersFirstThenByTheChosenOrder() throws {
        let fileManager = FileManager.default
        let small = try file("b.stl").url, big = root.appending(path: "a.stl")
        try Data(repeating: 0, count: 4096).write(to: big)
        try library.createFolder(in: root, named: "Z Folder")
        try fileManager.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000)], ofItemAtPath: big.path)
        try fileManager.setAttributes([.modificationDate: Date(timeIntervalSince1970: 2_000)], ofItemAtPath: small.path)
        let names = { (sort: LibrarySort) in FileLibrary.scan(self.root, sort: sort, root: self.root).map(\.url.lastPathComponent) }
        #expect(names(.name) == ["Z Folder", "a.stl", "b.stl"])
        #expect(names(.size) == ["Z Folder", "a.stl", "b.stl"])
        #expect(names(.modified) == ["Z Folder", "b.stl", "a.stl"])
    }

    @Test func childCountsIncludePlaceholders() throws {
        let parts = try library.createFolder(in: root, named: "Parts")
        _ = try file("a.stl", in: parts)
        try placeholder(for: "b.stl", size: 10, in: parts)
        try Data().write(to: parts.appending(path: ".DS_Store"))
        let counted = FileLibrary.withChildCounts(FileLibrary.scan(root, sort: .name, root: root))
        #expect(counted.first?.childCount == 2)
    }

    @Test func deletedItemsReadOldAbsoluteAndNewRelativeNotes() throws {
        let trash = root.appending(path: ".recently-deleted", directoryHint: .isDirectory)
        // Newer: below the library folder. Older: an absolute path.
        let newer = trash.appending(path: "1", directoryHint: .isDirectory)
        let older = trash.appending(path: "2", directoryHint: .isDirectory)
        for slot in [newer, older] { try FileManager.default.createDirectory(at: slot, withIntermediateDirectories: true) }
        try Data("Parts/a.stl".utf8).write(to: newer.appending(path: ".origin"))
        _ = try file("a.stl", in: newer)
        try Data("/old/place/b.stl".utf8).write(to: older.appending(path: ".origin"))
        // Not downloaded here yet: only its placeholder.
        try placeholder(for: "b.stl", size: 10, in: older)
        // A slot without a note is never listed.
        let noted = trash.appending(path: "3", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: noted, withIntermediateDirectories: true)
        _ = try file("c.stl", in: noted)

        let items = FileLibrary.deletedItems(in: [trash], root: root).sorted { $0.name < $1.name }
        #expect(items.map(\.name) == ["a", "b"])
        #expect(items[0].original == root.appending(path: "Parts/a.stl"))
        #expect(items[0].isDownloaded)
        #expect(items[1].original.path == "/old/place/b.stl")
        // Listed under its real name, in its slot.
        #expect(items[1].stored.lastPathComponent == "b.stl")
        #expect(items[1].stored.deletingLastPathComponent().lastPathComponent == older.lastPathComponent)
        #expect(!items[1].isDownloaded)
    }

    @Test func uniqueNameCountsICloudPlaceholders() throws {
        try Data().write(to: root.appending(path: ".a.stl.icloud"))
        #expect(FileLibrary.uniqueURL(for: "a.stl", in: root).lastPathComponent == "a 2.stl")
    }

    // MARK: Drops

    /// A drop of the library's own files moves them, never imports a copy; one where
    /// they already lie does nothing; a folder never goes onto or into itself.
    @Test func dropsOfLibraryFilesMoveOnlyWhereTheyCan() throws {
        let test = try library.createFolder(in: root, named: "Test")
        let inner = try library.createFolder(in: test, named: "Inner")
        let kako = try file("Kako.stl").url
        // Outside the library: imported as a copy, so never in the moves.
        let outsideFolder = FileManager.default.temporaryDirectory.appending(path: "FacetsTests-out-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: outsideFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: outsideFolder) }
        let outside = outsideFolder.appending(path: "Other.stl")
        try Data().write(to: outside)

        // Onto a folder card: moves in.
        #expect(FileLibrary.dropMoves([kako], into: test, root: root) == [kako])
        // Onto the page of the folder it's in: nothing.
        #expect(FileLibrary.dropMoves([kako], into: root, root: root).isEmpty)
        // A folder onto itself or into its own subfolder: nothing (no alert either).
        #expect(FileLibrary.dropMoves([test], into: test, root: root).isEmpty)
        #expect(FileLibrary.dropMoves([test], into: inner, root: root).isEmpty)
        // Another folder's page: moves there.
        #expect(FileLibrary.dropMoves([kako, inner], into: root.appending(path: "Test/Inner"), root: root) == [kako])
        #expect(FileLibrary.dropMoves([outside], into: test, root: root).isEmpty)
        // The temporary folder is under /var, a symlink to /private/var; either spelling is the library.
        let resolved = URL(fileURLWithPath: kako.resolvingSymlinksInPath().path)
        #expect(FileLibrary.dropMoves([resolved], into: root, root: root).isEmpty)
        #expect(FileLibrary.dropMoves([resolved], into: test, root: root) == [resolved])
    }

    /// A move into a folder shows in its recount, and a file arriving inside a
    /// subfolder from outside the app reaches that subfolder's watcher (the open
    /// folder's own watcher never hears of it).
    @Test func subfolderCountsFollowFilesArrivingInside() async throws {
        let test = try library.createFolder(in: root, named: "Test")
        try library.move([try file("Kako.stl")], to: test)
        let counted = FileLibrary.withChildCounts(FileLibrary.scan(root, sort: .name, root: root))
        #expect(counted.map(\.childCount) == [1])

        let heard = Heard()
        let watchers = FolderWatcher.subfolders(of: counted) { heard.value = true }
        #expect(watchers.count == 1)
        try Data().write(to: test.appending(path: "Synced.stl"))
        for _ in 0..<50 where !heard.value { try await Task.sleep(for: .milliseconds(20)) }
        #expect(heard.value)
        #expect(FileLibrary.withChildCounts(FileLibrary.scan(root, sort: .name, root: root)).map(\.childCount) == [2])
    }

    /// "File Not Found": the sending app deleted its file before it was read.
    @Test func aReceivedFileOutlivesItsSender() async throws {
        let sent = try file("boat.3mf", in: root).url
        let contents = try Data(contentsOf: sent)
        var received: ReceivedFile? = ReceivedFile(sent)
        _ = await received?.copy() // Opened in the background: without this the file could be gone first.
        try FileManager.default.removeItem(at: sent)
        let copy = try #require(await received?.copy())
        #expect(copy.lastPathComponent == "boat.3mf")
        #expect(ReceivedFile.isCopy(copy) && !ReceivedFile.isCopy(sent))
        #expect(try Data(contentsOf: copy) == contents)
        // Twice gives the whole file again; let go, the copy goes too.
        #expect(await received?.copy() == copy)
        #expect(try Data(contentsOf: copy) == contents)
        received = nil
        #expect(!FileManager.default.fileExists(atPath: copy.path))
        #expect(await ReceivedFile(sent).copy() == nil)
    }

    @Test(arguments: [
        ("Containers/Data/Application/1-A/tmp/a.3mf", true),
        ("Containers/Data/Application/1-A/Library/Caches/x/a.3mf", true),
        ("Containers/Shared/AppGroup/1-A/tmp/a.3mf", true),
        ("Containers/Data/Application/1-A/Documents/tmp/a.3mf", false),
        ("Library/Mobile Documents/com~apple~CloudDocs/tmp/a.3mf", false),
    ])
    func onlyAnAppsOwnTemporaryFolderCounts(_ path: String, _ expected: Bool) {
        #expect(ReceivedFile(URL(filePath: "/private/var/mobile/" + path)).isTemporary == expected)
    }

    /// Leaving Recents cancels its rows' waits: each went round flat out on the main thread.
    @Test func aCancelledWaitEndsAtOnce() async throws {
        let (library, _, _, _) = try starting(cloudAfter: .seconds(1))
        let start = ContinuousClock.now
        let wait = Task { await library.settle() }
        wait.cancel()
        #expect(await wait.value == false)
        #expect(ContinuousClock.now - start < .milliseconds(500))
    }

    /// A library starting on the device folder, whose iCloud answers after `delay`.
    private func starting(cloudAfter delay: Duration, copy: String = "boat.3mf") throws -> (library: FileLibrary, device: URL, cloud: URL, sent: URL) {
        let device = root.appending(path: "Device", directoryHint: .isDirectory), cloud = root.appending(path: "Cloud", directoryHint: .isDirectory)
        for folder in [device.appending(path: "Inbox"), cloud] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let connection = FileLibrary.Connection(
            device: device,
            cloud: { try? await Task.sleep(for: delay); return cloud },
            moveDeviceFiles: { await LibraryLocation.moveDeviceFiles(from: device, into: $0) { try FileManager.default.moveItem(at: $0, to: $1) } },
            use: { _, _ in }
        )
        return (FileLibrary(root: device, location: .device, connection: connection), device, cloud, try file(copy, in: device.appending(path: "Inbox")).url)
    }

    /// "File Not Found" on a file just sent from another app: it went to the device
    /// folder, and connecting to iCloud moved it on before the viewer read it.
    @Test func aSentCopyKeepsItsAddressWhileICloudConnects() async throws {
        let (library, _, cloud, sent) = try starting(cloudAfter: .milliseconds(100))
        async let connected: Void = library.connectToICloud()
        let place = await library.place(for: sent)
        await connected
        await library.connectToICloud()
        #expect(place.url.path == cloud.appending(path: "boat.3mf").path && !place.isExternal)
        #expect(FileManager.default.fileExists(atPath: place.url.path))
        // Handed over a second time: the same model, not a dead address or a copy.
        #expect(await library.place(for: sent).url == place.url)
        // The same name again is a new file.
        try file("boat.3mf", in: sent.deletingLastPathComponent())
        #expect(await library.place(for: sent).url.lastPathComponent == "boat 2.3mf")
    }

    /// iCloud's first setup can take long: the file opens from the Inbox meanwhile,
    /// which connecting leaves alone.
    @Test func aSentCopyOpensWhenICloudIsSlow() async throws {
        let (library, _, _, sent) = try starting(cloudAfter: .milliseconds(400))
        let place = await library.place(for: sent, within: .milliseconds(50))
        #expect(place.url == sent && place.isExternal)
        await library.connectToICloud()
        #expect(FileManager.default.fileExists(atPath: sent.path))
    }

    /// A file opened from On My iPhone › Facets is followed into iCloud.
    @Test func aDeviceFileIsFollowedIntoICloud() async throws {
        let (library, device, cloud, _) = try starting(cloudAfter: .milliseconds(50))
        let parts = device.appending(path: "Parts", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: parts, withIntermediateDirectories: true)
        let place = await library.place(for: try file("a.stl", in: parts).url)
        #expect(place.url.path == cloud.appending(path: "Parts/a.stl").path && !place.isExternal)
        #expect(FileManager.default.fileExists(atPath: place.url.path))
        // A new file with a moved one's name is itself.
        try FileManager.default.createDirectory(at: parts, withIntermediateDirectories: true)
        let new = try file("a.stl", in: parts).url
        #expect(await library.place(for: new).url == new)
    }
}

@MainActor private final class Heard {
    var value = false
}
