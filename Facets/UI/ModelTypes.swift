import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// Declared by the system; imported in Info.plist as well for older lookups.
    static let stlModel = UTType(importedAs: "public.standard-tesselated-geometry-format")
    /// Bambu Studio's identifier, which other 3MF apps on Apple platforms share.
    static let threeMFModel = UTType(importedAs: "com.bambulab.3mf")

    /// Wavefront OBJ, declared by the system.
    static let objModel = UTType(importedAs: "public.geometry-definition-format")

    static let models: [UTType] = [.stlModel, .threeMFModel, .objModel]
}

extension EnvironmentValues {
    /// Source for the zoom transition from a library card into the viewer.
    @Entry var zoomNamespace: Namespace.ID?
}

extension View {
    @ViewBuilder
    func zoomSource(id: some Hashable, in namespace: Namespace.ID?) -> some View {
        if let namespace {
            matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }

    @ViewBuilder
    func zoomDestination(id: some Hashable, in namespace: Namespace.ID?) -> some View {
        #if os(iOS)
        if let namespace {
            navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            self
        }
        #else
        self
        #endif
    }
}

extension View {
    /// Where a drop will land while something is dragged over it: the dashed tint
    /// outline, round the whole page (the defaults: outside the grid's margins and
    /// `LibraryCard.outlineRoom`, so it rings the cards) or a folder's card or row.
    func dropHighlight(_ isTargeted: Bool, cornerRadius: CGFloat = Radius.dropTarget, inset: CGFloat = Spacing.xs) -> some View {
        overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(.tint, style: StrokeStyle(lineWidth: Stroke.outline, dash: Stroke.dropTargetDash))
                    .padding(inset)
                    .allowsHitTesting(false)
            }
        }
    }
}

extension View {
    /// A drop target says what a drop of one of the library's own cards does there: it
    /// moves (no copy "+"), or nothing happens where the file already is, so the drag is
    /// called off; accepted instead, the card shrinks away as if it had gone somewhere.
    /// Files from elsewhere are copies. iOS 26 can't tell, so it keeps the system's badge.
    @ViewBuilder
    func movesLocalDrops(to folder: URL, root: URL) -> some View {
        if #available(iOS 27, macOS 26, *) {
            dropConfiguration { DropConfiguration(operation: $0.localSession == nil ? .copy : LibraryDrag.operation(to: folder, root: root)) }
        } else {
            self
        }
    }

    /// Whether the drag over this page began inside Facets. On iOS that's a card from
    /// the folder on screen. Always false before iOS 27, which can't tell.
    /// Keeps `isTargeted` true to the drag as well: a drop that's called off never clears
    /// it, and the "Move to …" chip stayed up. That card comes straight back, too.
    @ViewBuilder
    func tracksLocalDrag(_ isLocal: Binding<Bool>, isTargeted: Binding<Bool>) -> some View {
        #if os(iOS)
        if #available(iOS 27, *) {
            onDropSessionUpdated { session in
                isLocal.wrappedValue = session.localSession != nil
                isTargeted.wrappedValue = session.phase == .entering || session.phase == .active
                if case .ended(.cancel) = session.phase { LibraryDrag.shared.absence.callOff() }
            }
        } else {
            self
        }
        #else
        // shortcut: on the Mac a local drag may come from another window's folder, so the page keeps its outline.
        self
        #endif
    }

    #if os(macOS)
    /// A library card or row as a drag source, carrying its file URL: dropped on a folder's
    /// card or row it moves there (`FileLibrary.dropMoves`), out to the Finder or a slicer
    /// it's the file. A selected card brings the whole selection, with
    /// `.libraryDragContainer(selection:)` round the cards. iOS: `.libraryCardActions`.
    func libraryDraggable(_ item: LibraryItem) -> some View {
        // The drag's picture stops at the view's edge, and a selected card's outline and
        // name wash sit outside it: take them in, then give the space back.
        padding(Size.dragPictureRoom)
            .draggable(containerItemID: item.url)
            .padding(-Size.dragPictureRoom)
    }
    #endif

    /// Round the library's cards or rows on the Mac: a drag from a selected one carries
    /// the whole selection. Nothing on iOS, which has no
    /// multi-selection in the library to carry.
    @ViewBuilder
    func libraryDragContainer(selection: Set<URL>) -> some View {
        #if os(macOS)
        dragContainer(for: URL.self, itemID: \.self) { (urls: [URL]) in urls }
            .dragContainerSelection(Array(selection))
        #else
        self
        #endif
    }
}

/// The library card being dragged, for its own place and the places it can be dropped.
@MainActor @Observable
final class LibraryDrag {
    static let shared = LibraryDrag()
    /// Set as an iOS drag begins; the Mac's drags don't say.
    @ObservationIgnored var source: URL?
    var absence = CardAbsence<DragSession.ID>()

    func update(_ session: DragSession, of card: URL) {
        let id = session.id
        switch session.phase {
        case .initial, .active:
            source = card
            guard absence.drag != id else { return }
            absence.begin(id, card: card)
            // A card once stayed invisible after its drag, so its place fills again
            // after a while even if the drag's end never arrives.
            Task {
                try? await Task.sleep(for: Motion.dragLimit)
                absence.end(id)
            }
        default:
            absence.end(id)
        }
    }

    @available(iOS 27, macOS 26, *)
    static func operation(to folder: URL, root: URL) -> DropOperation {
        guard let source = shared.source else { return .move }
        guard LibraryLocation.contains(source, in: root) else { return .copy }
        return FileLibrary.dropMoves([source], into: folder, root: root).isEmpty ? .cancel : .move
    }
}

#if os(iOS)
extension View {
    /// A grid card's long-press menu and its drag, under one picture. A List row gets
    /// neither: a drag begun on one doesn't land on anything in the app (seen on iOS 27.0).
    func libraryCardActions(_ item: LibraryItem, @ViewBuilder menu: () -> some View) -> some View {
        modifier(CardActions(item: item, menu: menu()))
    }
}

/// The menu and the drag each get the same picture. Left to the system, the menu jumps to
/// the screen's corner as a drag leaves it (iPadOS 27.3), and the drag's picture fades
/// almost away as the menu closes, then comes back a different size.
private struct CardActions<Menu: View>: ViewModifier {
    let item: LibraryItem
    let menu: Menu
    /// The card's width: the same size finds the picture the card already shows.
    @State private var width = Size.gridCardMin
    @State private var shown: ObjectIdentifier?
    @Environment(ViewerSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var isAway: Bool { LibraryDrag.shared.absence.card == item.url }

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onPreferenceChange(ThumbnailShown.self) { shown = $0 }
            // Pressed again just after a drop, the card lifts without its menu: only its
            // picture then, or the whole card shows in a square-cornered box.
            .contentShape(.dragPreview, CardPicture())
            .draggable(LibraryDragItem(url: item.url)) { picture }
            .modifier(DragProgress(url: item.url))
            .contextMenu { menu } preview: { picture }
            // The card's place is empty until the drag ends. Left to the system, it
            // stays full, or empties and fills again mid-drag when a menu was open.
            // Outside the menu: the lifted card starts as a live copy of what's inside,
            // and went blank with it.
            .animation(isAway ? nil : Motion.animation(Motion.standard, reduceMotion: reduceMotion)) { $0.opacity(isAway ? 0 : 1) }
    }

    private var picture: LiftedCard { LiftedCard(item: item, width: width, settings: settings, shown: shown) }
}

private struct DragProgress: ViewModifier {
    let url: URL

    func body(content: Content) -> some View {
        if #available(iOS 27, *) {
            content.onDragSessionUpdated { LibraryDrag.shared.update($0, of: url) }
        } else {
            content
        }
    }
}

/// A card's picture at the card's own size: what its menu shows and a drag carries.
private struct LiftedCard: View {
    let item: LibraryItem
    let width: CGFloat
    let settings: ViewerSettings
    /// The picture the card shows. A lifted picture is kept from one press to the next,
    /// so one made before the card's had arrived stayed a grey cube.
    let shown: ObjectIdentifier?

    var body: some View {
        Group {
            if item.isFolder {
                FolderTile()
            } else {
                ModelThumbnail(url: item.url, size: item.size, modified: item.modified, isDownloaded: item.isDownloaded)
                    .id(shown)
            }
        }
        .frame(width: width, height: width)
        .contentShape([.contextMenuPreview, .dragPreview], .rect(cornerRadius: Radius.tile))
        // Previews render outside this view's environment and its window, where
        // `.accentColor` is the system's blue: so the asset by name.
        .tint(Color("AccentColor"))
        .environment(settings)
    }
}

/// The picture's part of a card: the rounded square across its top, above the name.
private struct CardPicture: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        Path(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.width), cornerRadius: Radius.tile)
    }
}

/// What a library card or row carries on iOS: the model file itself, listed first as the
/// preferred form, for another app (Files, a slicer) that can't open a path inside
/// Facets; and its file URL, which a drop in the library reads to move it (a folder
/// carries only that). The Mac's pasteboard hands
/// the Finder the file from the URL alone.
struct LibraryDragItem: Transferable {
    let url: URL

    func isModel(_ type: UTType) -> Bool {
        url.pathExtension.lowercased() == type.preferredFilenameExtension
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .stlModel) { SentTransferredFile($0.url) }
            .exportingCondition { $0.isModel(.stlModel) }
        FileRepresentation(exportedContentType: .threeMFModel) { SentTransferredFile($0.url) }
            .exportingCondition { $0.isModel(.threeMFModel) }
        FileRepresentation(exportedContentType: .objModel) { SentTransferredFile($0.url) }
            .exportingCondition { $0.isModel(.objModel) }
        ProxyRepresentation(exporting: \.url)
    }
}
#endif
