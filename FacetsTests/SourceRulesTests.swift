import Foundation
import Testing

/// The app's Swift sources, read from the repository at test time (the tests run on
/// the Mac from the checkout, so the root is found from this file's own path).
enum RepoSources {
    struct Line {
        let file: String
        let number: Int
        let text: String
        var location: String { "\(file):\(number)" }
        var isComment: Bool { text.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
    }

    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static let folders = ["Facets", "FacetsPreview", "FacetsThumbnail", "Shared"]

    /// Every Swift file under `folders`, by path relative to the root.
    static let files: [(path: String, text: String)] = folders.flatMap { folder -> [(path: String, text: String)] in
        let base = root.appendingPathComponent(folder).resolvingSymlinksInPath()
        guard let walk = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { return [] }
        return walk.compactMap { item in
            guard let url = (item as? URL)?.resolvingSymlinksInPath(), url.pathExtension == "swift",
                  let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            return (folder + url.path.dropFirst(base.path.count), text)
        }
    }.sorted { $0.path < $1.path }

    static let lines: [Line] = files.flatMap { file in
        file.text.components(separatedBy: "\n").enumerated().map { Line(file: file.path, number: $0.offset + 1, text: $0.element) }
    }
}

/// Hand-built forms of the jobs DESIGN.md's Shared pieces table gives to one piece,
/// checked over the source so a screen can't go around the piece again. A line opts
/// out with a trailing `// rule-ok: <reason>` when the pattern is deliberate there.
@Suite struct SourceRulesTests {
    typealias Line = RepoSources.Line

    static func violations(except allowed: Set<String> = [], _ matches: (Line) -> Bool) -> [String] {
        RepoSources.lines
            .filter { !$0.text.contains("rule-ok:") && !$0.isComment && !allowed.contains(($0.file as NSString).lastPathComponent) && matches($0) }
            .map { "\($0.location): \($0.text.trimmingCharacters(in: .whitespaces))" }
    }

    static func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    /// Number literals in `text`, other than 0 (which needs no token).
    static func nonZeroNumbers(_ text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: #"(?<![A-Za-z0-9_.])\d+(?:\.\d+)?(?![A-Za-z0-9_])"#)
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .filter { Double($0) != 0 }
    }

    /// What's inside the parentheses of every `.padding(` on the line.
    static func paddingArguments(_ text: String) -> [String] {
        var found: [String] = []
        var rest = text[...]
        while let start = rest.range(of: ".padding(") {
            var depth = 1, end = start.upperBound
            while end < rest.endIndex, depth > 0 {
                if rest[end] == "(" { depth += 1 } else if rest[end] == ")" { depth -= 1 }
                end = rest.index(after: end)
            }
            found.append(String(rest[start.upperBound..<rest.index(before: end)]))
            rest = rest[end...]
        }
        return found
    }

    /// A page that can be empty sets its own background: iOS drops an empty List's, so it's
    /// white beside the grey pages (an empty folder, 31 Dec; Search and Recents, 1 Jan).
    @Test func emptyPagesHaveTheGroupedBackground() {
        let pages = RepoSources.files.filter { ($0.path.hasPrefix("Facets/Library/") || $0.path.hasPrefix("Facets/Settings/")) && $0.text.contains("ContentUnavailableView") }
        #expect(pages.count >= 5)
        let bare = pages.filter { !$0.text.contains(".background(Color.groupedBackground)") && !$0.text.contains(".groupedPage()") }.map(\.path)
        #expect(bare.isEmpty, "add .groupedPage() to the list: \(bare)")
    }

    /// The rules must actually read the code.
    @Test func sourcesWereFound() {
        #expect(RepoSources.files.count > 50)
        #expect(RepoSources.files.contains { $0.path == "Facets/UI/Symbols.swift" })
    }

    /// One glyph per concept (batch 2 found the same concept drawn with different
    /// symbols). App Shortcuts' metadata needs literals, so those lines opt out.
    @Test func symbolsComeFromSymbols() {
        let found = Self.violations(except: ["Symbols.swift"]) { Self.matches(#"\b(systemImage|systemName|systemImageName|systemSymbolName)\s*:\s*""#, $0.text) }
        #expect(found.isEmpty, "use a Symbol constant (Facets/UI/Symbols.swift): \(found)")
    }

    /// Floating glass is a card or a chip, so every card and chip has the same shape and glass.
    @Test func glassComesFromCardOrChip() {
        let found = Self.violations(except: ["GlassCard.swift", "GlassChip.swift"]) { $0.text.contains("glassEffect(") }
        #expect(found.isEmpty, "use .glassCard(...) or .glassChip(...): \(found)")
    }

    /// A Bool binding round an optional: one helper, so setting false always clears it.
    @Test func optionalBindingsUseIsPresent() {
        let found = Self.violations { Self.matches(#"Binding\s*\(\s*get:\s*\{[^}]*[!=]=\s*nil"#, $0.text) }
        #expect(found.isEmpty, "use $optional.isPresent (Alerts.swift): \(found)")
    }

    /// Security scope is started and stopped in one place, so it can't leak. The few
    /// long-lived holds (a Browse location, an external file open in the viewer) opt out.
    @Test func securityScopeIsBalanced() {
        let found = Self.violations(except: ["Platform.swift"]) { $0.text.contains("startAccessingSecurityScopedResource") }
        #expect(found.isEmpty, "use url.withSecurityScope { } (Platform.swift): \(found)")
    }

    /// iCloud placeholders (".Name.stl.icloud") are read in one place.
    @Test func iCloudPlaceholdersComeFromICloudFile() {
        let found = Self.violations(except: ["ICloudFile.swift"]) { $0.text.contains(#".icloud""#) }
        #expect(found.isEmpty, "use ICloudFile: \(found)")
    }

    /// An error alert is one piece, with one title rule and one button.
    @Test func errorAlertsComeFromAlerts() {
        let found = Self.violations(except: ["Alerts.swift"]) { $0.text.contains(#"Button("OK", role: .cancel)"#) }
        #expect(found.isEmpty, "use .errorAlert(...) (Alerts.swift): \(found)")
    }

    /// Asking before a delete or clear is one centred alert: a confirmation dialog is a
    /// popover on iPhone and iPad that pointed at blank space (build 24, Recently Deleted).
    @Test func deleteQuestionsComeFromConfirmAlert() {
        let found = Self.violations { $0.text.contains(".confirmationDialog(") }
        #expect(found.isEmpty, "use .confirmAlert(...) (Alerts.swift): \(found)")
    }

    /// Radii, spacing and padding are tokens (batch 2 replaced dozens of typed-in values).
    @Test func sizesAreTokens() {
        let found = Self.violations(except: ["Tokens.swift"]) { line in
            if let m = line.text.range(of: #"(cornerRadius|spacing)\s*:\s*-?\d+(\.\d+)?"#, options: .regularExpression),
               !Self.nonZeroNumbers(String(line.text[m])).isEmpty { return true }
            return Self.paddingArguments(line.text).contains { !Self.nonZeroNumbers($0).isEmpty }
        }
        #expect(found.isEmpty, "use Spacing, Radius, ChipPadding or CardPadding (Shared/Tokens.swift): \(found)")
    }

    /// Motion is a token, so it can honour Reduce Motion in one place.
    @Test func animationsAreTokens() {
        let found = Self.violations(except: ["Tokens.swift"]) { Self.matches(#"(withAnimation|\.animation)\(\s*\.[a-z]"#, $0.text) }
        #expect(found.isEmpty, "use Motion and Motion.animation(_:reduceMotion:) (Shared/Tokens.swift): \(found)")
    }

    /// The picture a 3MF carries is found and decoded in one place for both Quick Look extensions.
    @Test func packagePicturesComeFromMeshKit() {
        let found = Self.violations { ($0.file.hasPrefix("FacetsPreview/") || $0.file.hasPrefix("FacetsThumbnail/")) && Self.matches(#"\b(UIImage|NSImage)\(data:"#, $0.text) }
        #expect(found.isEmpty, "use ThreeMFReader.thumbnailImage(at:) (MeshKit): \(found)")
    }

    /// A toast's clearance is worked out by the host, never passed in by a screen.
    @Test func toastHostWorksOutItsClearance() {
        let found = Self.violations { $0.text.contains(".toastHost(clearance") }
        #expect(found.isEmpty, "use .toastHost() or .toastHost(aboveBottomToolbar:) (Toasts.swift): \(found)")
    }

    /// Where a drop lands is drawn once, for the page and for folder cards and rows alike.
    @Test func dropOutlinesComeFromDropHighlight() {
        let found = Self.violations(except: ["ModelTypes.swift", "Tokens.swift"]) { $0.text.contains("dropTargetDash") }
        #expect(found.isEmpty, "use .dropHighlight(_:cornerRadius:inset:) (ModelTypes.swift): \(found)")
    }

    /// A Shortcut or Siri can start Facets with no window: a lookup made before the
    /// library is in its place misses every model kept in iCloud.
    @Test func shortcutsWaitForTheLibrary() throws {
        let text = try String(contentsOf: RepoSources.root.appending(path: "Facets/App/SystemIntegration.swift"), encoding: .utf8)
        let entries = text.matches(of: /func (entities|suggestedEntities|perform)\([^\n]*\{\n(?<first>[^\n]*)/)
        #expect(entries.count >= 5)
        for entry in entries { #expect(entry.first.contains("await FileLibrary.shared.settle()"), "\(entry.0)") }
    }

    /// A library drag is set up once, so the Mac's selection drag and iOS's file drag can't drift.
    @Test func dragSourcesComeFromLibraryDraggable() {
        let found = Self.violations(except: ["ModelTypes.swift"]) { Self.matches(#"\.(draggable|onDrag|dragContainer)\("#, $0.text) }
        #expect(found.isEmpty, "use .libraryCardActions(_:menu:) on iOS, .libraryDraggable(_:) and .libraryDragContainer(selection:) on the Mac (ModelTypes.swift): \(found)")
    }

    /// A selected card's outline is drawn outside the card, where the Mac's drag picture
    /// stops: the drag takes in that much more.
    @Test func macDragPictureTakesInTheSelection() throws {
        let text = try String(contentsOf: RepoSources.root.appending(path: "Facets/UI/ModelTypes.swift"), encoding: .utf8)
        #expect(text.contains(/padding\(Size\.dragPictureRoom\)\s*\.draggable\(containerItemID: item\.url\)\s*\.padding\(-Size\.dragPictureRoom\)/))
        #expect(Size.dragPictureRoom >= Stroke.outline && Size.dragPictureRoom >= Spacing.xs)
    }

    /// Left to the system, the Mac Settings bar fades in and out under the pointer.
    @Test func macSettingsBarKeepsItsBackground() throws {
        let text = try String(contentsOf: RepoSources.root.appending(path: "Facets/App/FacetsApp.swift"), encoding: .utf8)
        #expect(text.contains(".toolbarBackgroundVisibility(.visible, for: .windowToolbar)"))
    }

    /// A Mac Settings tab and the window's title while it shows say the same.
    @Test func macSettingsTabsMatchTheirTitles() throws {
        let window = try String(contentsOf: RepoSources.root.appending(path: "Facets/App/FacetsApp.swift"), encoding: .utf8)
        let tabs = window.matches(of: /Tab\("(?<title>[^"]+)", systemImage: [^{]*\{ (?<view>\w+)\(\) \}/)
        #expect(tabs.count >= 4)
        for tab in tabs {
            let screen = try #require(RepoSources.files.first { $0.text.contains("struct \(tab.view): View") }?.text)
            #expect(screen.contains(".navigationTitle(\"\(tab.title)\")"), "\(tab.view) isn't titled \(tab.title)")
        }
    }

    /// A long-press menu without its own picture jumps to the corner as a drag leaves it,
    /// and a card whose place empties inside its menu is blank as the drag begins.
    @Test func gridCardMenusCarryTheCardsPicture() throws {
        let text = try String(contentsOf: RepoSources.root.appending(path: "Facets/UI/ModelTypes.swift"), encoding: .utf8)
        #expect(text.contains(/\.draggable\(LibraryDragItem\(url: item\.url\)\) \{ picture \}[^}]*\.contextMenu \{ menu \} preview: \{ picture \}\s*(\/\/[^\n]*\s*)*\.animation\(isAway [^\n]*\.opacity\(isAway/))
    }

    /// A card's place empties for its drag and always fills again, whatever order the
    /// system reports the drag in.
    @Test func draggedCardsComeBack() throws {
        let card = URL(filePath: "/Library/Test/Bracket.stl")
        var absence = CardAbsence<Int>()
        absence.begin(1, card: card)
        #expect(absence.card == card)
        absence.end(1)
        absence.begin(1, card: card)
        #expect(absence.card == nil)
        absence.begin(2, card: card)
        absence.end(1)
        #expect(absence.card == card)
        absence.end(2)
        #expect(absence.card == nil)
        // Let go where nothing happens: back at once, and the drag's late reports change nothing.
        absence.begin(3, card: card)
        absence.callOff()
        #expect(absence.card == nil)
        absence.begin(3, card: card)
        absence.end(3)
        #expect(absence.card == nil)
        let text = try String(contentsOf: RepoSources.root.appending(path: "Facets/UI/ModelTypes.swift"), encoding: .utf8)
        #expect(text.contains("Task.sleep(for: Motion.dragLimit)"))
    }

    /// A drop that's called off never clears `isTargeted`: the page's drop session has to,
    /// or "Move to Library" stays on screen after the drag.
    @Test func calledOffDropsClearThePage() throws {
        let types = try String(contentsOf: RepoSources.root.appending(path: "Facets/UI/ModelTypes.swift"), encoding: .utf8)
        #expect(types.contains("isTargeted.wrappedValue = session.phase == .entering || session.phase == .active"))
        #expect(types.contains("if case .ended(.cancel) = session.phase { LibraryDrag.shared.absence.callOff() }"))
        let page = try String(contentsOf: RepoSources.root.appending(path: "Facets/Library/FolderView.swift"), encoding: .utf8)
        #expect(page.contains(".tracksLocalDrag($localDrag, isTargeted: $dropTargeted)"))
    }

    /// A lifted card is drawn once and kept: it takes any picture in memory, and is made
    /// again when the card's own picture arrives, or it stays a cloud or a grey cube.
    @Test func liftedCardsShowTheCardsPicture() throws {
        let thumbnail = try String(contentsOf: RepoSources.root.appending(path: "Facets/Library/ModelThumbnail.swift"), encoding: .utf8)
        #expect(thumbnail.contains("let image = image ?? ThumbnailStore.shared.cached(key)"))
        #expect(thumbnail.contains("ThumbnailStore.shared.cachedShared(for: url"))
        let types = try String(contentsOf: RepoSources.root.appending(path: "Facets/UI/ModelTypes.swift"), encoding: .utf8)
        #expect(types.contains(".onPreferenceChange(ThumbnailShown.self) { shown = $0 }"))
        #expect(types.contains(".id(shown)"))
    }

    /// The text from a `.sheet(` or `.popover(` to the end of its content closure.
    static func presentedContent(in text: String) -> [(line: Int, text: Substring)] {
        var found: [(line: Int, text: Substring)] = []
        var from = text.startIndex
        while let start = text.range(of: #"\.(sheet|popover)\("#, options: .regularExpression, range: from..<text.endIndex) {
            from = start.upperBound
            guard let open = text[start.upperBound...].firstIndex(of: "{") else { break }
            var depth = 0, end = open
            repeat {
                if text[end] == "{" { depth += 1 } else if text[end] == "}" { depth -= 1 }
                end = text.index(after: end)
            } while depth > 0 && end < text.endIndex
            found.append((text[..<start.lowerBound].filter { $0 == "\n" }.count + 1, text[start.lowerBound..<end]))
        }
        return found
    }

    /// A Mac sheet takes its content's ideal size: the Move sheet showed no folders and
    /// the printer list ran off the window (batch 3 sweep). Every sheet or popover's
    /// content goes through `.sheetSize()`; one that isn't a list or form opts out.
    @Test func sheetsAreSized() {
        let found = RepoSources.files.flatMap { file in
            Self.presentedContent(in: file.text)
                .filter { !$0.text.contains("sheetSize()") && !$0.text.prefix { $0 != "\n" }.contains("rule-ok:") }
                .map { "\(file.path):\($0.line)" }
        }
        #expect(found.isEmpty, "end the sheet's content with .sheetSize() (Platform.swift): \(found)")
    }

    /// A file mapped whatever it's on stops the app when its disk is pulled out mid-read.
    @Test func filesAreMappedOnlyWhereSafe() {
        #expect(!DesignMapTests.source.contains("options: .alwaysMapped"), "use .mappedIfSafe")
    }

    /// VoiceOver read the canvas's actions in English in every language.
    @Test func canvasesSpeakTheUsersLanguage() {
        let silent = RepoSources.files.filter { file in
            file.text.components(separatedBy: "ModelCanvasView()").count > file.text.components(separatedBy: "words = .localized").count
        }.map(\.path)
        #expect(silent.isEmpty, "set canvas.words = .localized for each ModelCanvasView(): \(silent)")
        let undo = Self.violations { Self.matches(#"setActionName\(""#, $0.text) }
        #expect(undo.isEmpty, "an undo name is on screen (Edit > Undo): String(localized:): \(undo)")
    }

    /// "File Not Found" stayed up for every file sent after it: a cover whose item
    /// changes keeps its content's state unless the content's identity changes too.
    @Test func eachFileGetsItsOwnViewer() {
        let shared = RepoSources.files.filter { file in
            file.text.contains("item: $router.presented") && !file.text.contains(/ViewerScreen\(file: file[^\n]*\n(\s*\/\/[^\n]*\n)*\s*\.id\(file\)/)
        }.map(\.path)
        #expect(shared.isEmpty, "give the presented ViewerScreen .id(file): \(shared)")
    }

    /// "File Not Found": a sender can delete its file while the app waits, so it's held first.
    @Test func aSentFileIsHeldBeforeAnythingWaits() throws {
        let router = try #require(RepoSources.files.first { $0.path.hasSuffix("App/Router.swift") }?.text)
        let open = try #require(router.firstRange(of: "func open(_ url: URL, library: FileLibrary) {"), "keep Router.open synchronous")
        let held = try #require(router[open.upperBound...].firstRange(of: "ReceivedFile(url)"))
        #expect(!router[open.upperBound..<held.lowerBound].contains(/await|Task/))
    }

    /// AppKit still sends clicks to a view faded to nothing: the Finder's preview couldn't
    /// be turned. Each fade out is followed by hiding the same view.
    @Test func fadedViewsAreHidden() {
        let stuck = RepoSources.files.flatMap { file in
            file.text.matches(of: /(\w+)\.animator\(\)\.alphaValue = 0/)
                .filter { !file.text.contains("\($0.output.1).isHidden = true") }.map { "\(file.path): \($0.output.1)" }
        }
        #expect(stuck.isEmpty, "hide it in the animation's completion: \(stuck)")
    }

    /// The rules themselves: each catches its form, and an opt-out or a zero passes.
    @Test func rulesCatchWhatTheyShould() {
        #expect(Self.nonZeroNumbers("geometry.size.width * 0.2") == ["0.2"])
        #expect(Self.nonZeroNumbers("isSelected ? Spacing.xs : 0").isEmpty)
        #expect(Self.paddingArguments(#".padding(.top, 8).padding(f(x))"#) == [".top, 8", "f(x)"])
        #expect(Self.matches(#"Binding\s*\(\s*get:\s*\{[^}]*[!=]=\s*nil"#, "Binding(get: { item != nil }, set: { _ in })"))
        #expect(Self.matches(#"(withAnimation|\.animation)\(\s*\.[a-z]"#, "withAnimation(.snappy) {"))
        #expect(Self.matches(#"\b(UIImage|NSImage)\(data:"#, "image = NSImage(data: data)?.cgImage"))
        let sheets = Self.presentedContent(in: "a\n.sheet(item: $x) { y in\n  Z { w }\n}\n.sheet(isPresented: $b) { V().sheetSize() }")
        #expect(sheets.map(\.line) == [2, 5])
        #expect(!sheets[0].text.contains("sheetSize()") && sheets[1].text.contains("sheetSize()"))
    }
}
