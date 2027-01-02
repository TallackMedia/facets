import MeshKit
import QuickLook
import QuickLookThumbnailing
#if os(iOS)
import UIKit

/// Quick Look for STL, 3MF and OBJ: long-press a model in Files, or tap one in Mail or
/// Messages, and it turns in 3D right there, on Quick Look's own background: it shrinks
/// the preview to leave room for its bars, and a stage of ours ended in a hard edge there.
final class PreviewViewController: UIViewController, QLPreviewingController {
    private let canvas = ModelCanvasView()
    /// The file's thumbnail, the picture the system's zoom ends on, until the model is in.
    private let thumbnail = UIImageView()
    private let plateBar = PlateBar()
    private let tooLarge = TooLargeView()

    override func viewDidLoad() {
        super.viewDidLoad()
        // The size the system's zoom from the Files thumbnail ends at.
        canvas.fill = ModelSnapshotter.fill
        canvas.recenters = true
        canvas.words = .localized
        canvas.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(canvas)
        // Quick Look first shows the preview full screen under its bars, then, once it's
        // ready, shrinks the window to the space between them. Drawn in the safe area
        // from the start, the model is already where that leaves it, and doesn't jump.
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            canvas.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            canvas.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            canvas.topAnchor.constraint(equalTo: safe.topAnchor),
            canvas.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
        ])
        thumbnail.contentMode = .scaleAspectFit
        thumbnail.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(thumbnail)
        NSLayoutConstraint.activate([
            thumbnail.leadingAnchor.constraint(equalTo: canvas.leadingAnchor),
            thumbnail.trailingAnchor.constraint(equalTo: canvas.trailingAnchor),
            thumbnail.topAnchor.constraint(equalTo: canvas.topAnchor),
            thumbnail.bottomAnchor.constraint(equalTo: canvas.bottomAnchor),
        ])
        plateBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(plateBar)
        NSLayoutConstraint.activate([
            plateBar.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            plateBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -Spacing.lg),
        ])
        plateBar.onChange = { [weak self] id in self?.canvas.renderAppearance.plateID = id }
        tooLarge.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tooLarge)
        let margins = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            tooLarge.centerXAnchor.constraint(equalTo: margins.centerXAnchor),
            tooLarge.centerYAnchor.constraint(equalTo: margins.centerYAnchor),
            tooLarge.leadingAnchor.constraint(greaterThanOrEqualTo: margins.leadingAnchor, constant: Spacing.lg),
            tooLarge.topAnchor.constraint(greaterThanOrEqualTo: margins.topAnchor, constant: Spacing.lg),
        ])
        updateColors()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (controller: PreviewViewController, _) in
            controller.updateColors()
        }
    }

    private func updateColors() {
        canvas.renderAppearance.gridColor = RenderAppearance.gridColor(dark: traitCollection.userInterfaceStyle == .dark)
    }

    func preparePreviewOfFile(at url: URL) async throws {
        try await PreviewContent.prepare(url, scale: traitCollection.displayScale) { [weak self] picture in
            self?.thumbnail.image = UIImage(cgImage: picture)
        } show: { [weak self] content in
            self?.show(content)
        }
    }

    private func show(_ content: PreviewContent) {
        switch content {
        case .model(let model):
            canvas.renderAppearance.plateID = model.plates.first?.id
            canvas.setModel(model)
            plateBar.show(model.plates)
        case .tooLarge(let picture):
            canvas.isHidden = true
            tooLarge.show(picture)
        }
        UIView.animate(withDuration: Motion.handoff) { self.thumbnail.alpha = 0 }
    }
}

/// "‹ Plate 2 of 4 ›" under a multi-plate project: it says there's more than one, and
/// where Quick Look lets the preview be touched, the arrows step through them.
private final class PlateBar: UIVisualEffectView, PlateStepping {
    var onChange: ((Int) -> Void)?
    var steps = PlateSteps()
    private let label = UILabel()
    private let backButton = UIButton(type: .system)
    private let forwardButton = UIButton(type: .system)

    init() {
        super.init(effect: UIGlassEffect())
        cornerConfiguration = .capsule()
        isHidden = true
        label.font = UIFont.preferredFont(forTextStyle: .subheadline).withTraits(.traitBold)
        label.adjustsFontForContentSizeCategory = true
        for (button, symbol, name, by) in [(backButton, PlateSteps.previousSymbol, PlateSteps.previousName, -1), (forwardButton, PlateSteps.nextSymbol, PlateSteps.nextName, 1)] {
            button.setImage(UIImage(systemName: symbol), for: .normal)
            button.accessibilityLabel = name
            button.addAction(UIAction { [weak self] _ in self?.step(by) }, for: .primaryActionTriggered)
            NSLayoutConstraint.activate([
                button.widthAnchor.constraint(equalToConstant: Size.minTapTarget),
                button.heightAnchor.constraint(equalToConstant: Size.minTapTarget),
            ])
        }
        let stack = UIStackView(arrangedSubviews: [backButton, label, forwardButton])
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            stack.topAnchor.constraint(equalTo: contentView.topAnchor),
            stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func render() {
        isHidden = !steps.isNeeded
        label.text = steps.title
        label.accessibilityLabel = steps.accessibilityTitle
        backButton.isEnabled = steps.canGoBack
        forwardButton.isEnabled = steps.canGoForward
    }
}

/// A model too large to draw: the picture the file carries, if any, over a caption.
private final class TooLargeView: UIStackView {
    private let picture = UIImageView()
    private let caption = UILabel()

    init() {
        super.init(frame: .zero)
        axis = .vertical
        alignment = .center
        spacing = Spacing.lg
        isHidden = true
        picture.contentMode = .scaleAspectFit
        caption.text = PreviewContent.tooLargeCaption
        caption.font = .preferredFont(forTextStyle: .body)
        caption.adjustsFontForContentSizeCategory = true
        caption.textColor = .secondaryLabel
        caption.textAlignment = .center
        caption.numberOfLines = 0
        addArrangedSubview(picture)
        addArrangedSubview(caption)
        NSLayoutConstraint.activate([
            picture.widthAnchor.constraint(lessThanOrEqualToConstant: Size.quickLookPicture),
            picture.heightAnchor.constraint(lessThanOrEqualToConstant: Size.quickLookPicture),
            caption.widthAnchor.constraint(lessThanOrEqualToConstant: Size.emptyStateTextMaxWidth),
        ])
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ image: CGImage?) {
        picture.image = image.map { UIImage(cgImage: $0) }
        picture.isHidden = image == nil
        isHidden = false
    }
}

private extension UIFont {
    func withTraits(_ traits: UIFontDescriptor.SymbolicTraits) -> UIFont {
        fontDescriptor.withSymbolicTraits(traits).map { UIFont(descriptor: $0, size: 0) } ?? self
    }
}
#else
import AppKit
import Quartz

/// Quick Look for STL, 3MF and OBJ in the Finder: press Space on a model and it turns
/// in 3D, on Quick Look's own background.
final class PreviewViewController: NSViewController, QLPreviewingController {
    private let canvas = ModelCanvasView()
    /// The file's thumbnail, the picture the system's zoom ends on, until the model is in.
    private let thumbnail = NSImageView()
    private let plateBar = PlateBar()
    private let tooLarge = TooLargeView()

    override func loadView() {
        let stage = StageView()
        canvas.fill = ModelSnapshotter.fill
        canvas.recenters = true
        canvas.words = .localized
        stage.onAppearanceChange = { [weak self] dark in
            self?.canvas.renderAppearance.gridColor = RenderAppearance.gridColor(dark: dark)
        }
        canvas.frame = stage.bounds
        canvas.autoresizingMask = [.width, .height]
        stage.addSubview(canvas)
        thumbnail.imageScaling = .scaleProportionallyUpOrDown
        thumbnail.frame = stage.bounds
        thumbnail.autoresizingMask = [.width, .height]
        thumbnail.wantsLayer = true
        stage.addSubview(thumbnail)
        plateBar.translatesAutoresizingMaskIntoConstraints = false
        stage.addSubview(plateBar)
        NSLayoutConstraint.activate([
            plateBar.centerXAnchor.constraint(equalTo: stage.centerXAnchor),
            plateBar.bottomAnchor.constraint(equalTo: stage.bottomAnchor, constant: -Spacing.lg),
        ])
        plateBar.onChange = { [weak self] id in self?.canvas.renderAppearance.plateID = id }
        tooLarge.translatesAutoresizingMaskIntoConstraints = false
        stage.addSubview(tooLarge)
        NSLayoutConstraint.activate([
            tooLarge.centerXAnchor.constraint(equalTo: stage.centerXAnchor),
            tooLarge.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
            tooLarge.leadingAnchor.constraint(greaterThanOrEqualTo: stage.leadingAnchor, constant: Spacing.lg),
            tooLarge.topAnchor.constraint(greaterThanOrEqualTo: stage.topAnchor, constant: Spacing.lg),
        ])
        view = stage
        preferredContentSize = NSSize(width: 800, height: 600)
    }

    func preparePreviewOfFile(at url: URL) async throws {
        try await PreviewContent.prepare(url, scale: view.window?.backingScaleFactor ?? 2) { [weak self] picture in
            self?.thumbnail.image = NSImage(cgImage: picture, size: .zero)
        } show: { [weak self] content in
            self?.show(content)
        }
    }

    private func show(_ content: PreviewContent) {
        switch content {
        case .model(let model):
            canvas.renderAppearance.plateID = model.plates.first?.id
            canvas.setModel(model)
            plateBar.show(model.plates)
        case .tooLarge(let picture):
            canvas.isHidden = true
            tooLarge.show(picture)
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Motion.handoff
            thumbnail.animator().alphaValue = 0
        } completionHandler: { [thumbnail] in
            // Faded isn't gone: AppKit still gave it every drag meant for the model.
            MainActor.assumeIsolated { thumbnail.isHidden = true }
        }
    }
}

/// "‹ Plate 2 of 4 ›" under a multi-plate project, as on iOS: a glass capsule, the
/// label in the subheadline style, arrows with the same 44pt targets.
private final class PlateBar: NSGlassEffectView, PlateStepping {
    var onChange: ((Int) -> Void)?
    var steps = PlateSteps()
    private let label = NSTextField(labelWithString: "")
    private lazy var backButton = button(PlateSteps.previousSymbol, PlateSteps.previousName, #selector(goBack))
    private lazy var forwardButton = button(PlateSteps.nextSymbol, PlateSteps.nextName, #selector(goForward))

    init() {
        super.init(frame: .zero)
        isHidden = true
        label.font = NSFont.preferredFont(forTextStyle: .subheadline).withTraits(.bold)
        let stack = NSStackView(views: [backButton, label, forwardButton])
        stack.spacing = 0
        contentView = stack
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// A capsule at whatever height the text gives it.
    override func layout() {
        super.layout()
        cornerRadius = bounds.height / 2
    }

    private func button(_ symbol: String, _ name: String, _ action: Selector) -> NSButton {
        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: name) ?? NSImage(), target: self, action: action)
        button.isBordered = false
        button.setAccessibilityLabel(name)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: Size.minTapTarget),
            button.heightAnchor.constraint(equalToConstant: Size.minTapTarget),
        ])
        return button
    }

    @objc private func goBack() { step(-1) }
    @objc private func goForward() { step(1) }

    func render() {
        isHidden = !steps.isNeeded
        label.stringValue = steps.title
        label.setAccessibilityLabel(steps.accessibilityTitle)
        backButton.isEnabled = steps.canGoBack
        forwardButton.isEnabled = steps.canGoForward
    }
}

/// A model too large to draw, as on iOS: the file's picture, if any, over a caption.
private final class TooLargeView: NSStackView {
    private let picture = NSImageView()
    private let caption = NSTextField(wrappingLabelWithString: PreviewContent.tooLargeCaption)

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .centerX
        spacing = Spacing.lg
        isHidden = true
        picture.imageScaling = .scaleProportionallyDown
        caption.font = .preferredFont(forTextStyle: .body)
        caption.textColor = .secondaryLabelColor
        caption.alignment = .center
        caption.preferredMaxLayoutWidth = Size.emptyStateTextMaxWidth
        addArrangedSubview(picture)
        addArrangedSubview(caption)
        NSLayoutConstraint.activate([
            picture.widthAnchor.constraint(lessThanOrEqualToConstant: Size.quickLookPicture),
            picture.heightAnchor.constraint(lessThanOrEqualToConstant: Size.quickLookPicture),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(_ image: CGImage?) {
        picture.image = image.map { NSImage(cgImage: $0, size: .zero) }
        picture.isHidden = image == nil
        isHidden = false
    }
}

private extension NSFont {
    func withTraits(_ traits: NSFontDescriptor.SymbolicTraits) -> NSFont {
        NSFont(descriptor: fontDescriptor.withSymbolicTraits(traits), size: 0) ?? self
    }
}

/// No stage of our own on the Mac: the model sits on the Quick Look panel's own
/// translucent material, as the system's 3D preview does (it sets a clear
/// background), so it feels part of the Finder in light and dark. Only the grid
/// follows the appearance.
private final class StageView: NSView {
    var onAppearanceChange: ((Bool) -> Void)? {
        didSet { updateColors() }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    private func updateColors() {
        onAppearanceChange?(effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
    }
}
#endif

/// Which plate of a multi-plate project the preview shows.
struct PlateSteps {
    var plates: [Plate] = []
    private(set) var index = 0

    static let previousName = String(localized: "Previous Plate")
    static let nextName = String(localized: "Next Plate")
    static let previousSymbol = "chevron.left"
    static let nextSymbol = "chevron.right"

    var isNeeded: Bool { plates.count > 1 }
    var canGoBack: Bool { index > 0 }
    var canGoForward: Bool { index < plates.count - 1 }
    /// A page indicator, so by position; the plate's own name is spoken too.
    var title: String {
        String(localized: "Plate \(index + 1) of \(plates.count)", comment: "Quick Look: which plate of a multi-plate project is shown")
    }
    var accessibilityTitle: String {
        guard plates.indices.contains(index), let name = plates[index].name, !name.isEmpty else { return title }
        return String(localized: "Plate \(index + 1) of \(plates.count), \(name)", comment: "Quick Look, VoiceOver: which plate is shown, then its name")
    }

    /// Moves by one plate; the new plate's id, or nil at either end.
    mutating func step(_ by: Int) -> Int? {
        let next = index + by
        guard plates.indices.contains(next) else { return nil }
        index = next
        return plates[next].id
    }
}

/// What both platforms' plate bars share: showing a project's plates and stepping
/// through them. Each bar only draws `steps` in `render()`.
@MainActor
protocol PlateStepping: AnyObject {
    var steps: PlateSteps { get set }
    var onChange: ((Int) -> Void)? { get }
    func render()
}

extension PlateStepping {
    func show(_ plates: [Plate]) {
        steps = PlateSteps(plates: plates)
        render()
    }

    func step(_ by: Int) {
        guard let id = steps.step(by) else { return }
        render()
        onChange?(id)
    }
}

/// What the preview shows: the model, or, past the preview's limits or the memory it
/// has left (`QuickLookLimits`), the picture a 3MF carries over a caption, instead of
/// being stopped mid-load and leaving the system's file card.
enum PreviewContent {
    case model(Model3D)
    case tooLarge(picture: CGImage?)

    /// Loads `url` for the preview. When the system already has the file's thumbnail (the
    /// picture its zoom into Quick Look ends on), it goes to `picture` and this returns at
    /// once, so there's no "Loading…" in between; the model follows through `show`. If the
    /// load then fails, the thumbnail stays. Otherwise this waits for the load.
    @MainActor
    static func prepare(_ url: URL, scale: CGFloat, picture: (CGImage) -> Void, show: @escaping @MainActor (PreviewContent) -> Void) async throws {
        if let thumbnail = await systemThumbnail(url, scale: scale) {
            picture(thumbnail)
            Task { if let content = try? await load(url) { show(content) } }
            return
        }
        show(try await load(url))
    }

    /// The thumbnail Files or the Finder shows for the file, when it's ready within a
    /// moment (it usually is, from the system's cache); nil rather than wait for one.
    static func systemThumbnail(_ url: URL, scale: CGFloat) async -> CGImage? {
        let side = Size.quickLookPicture
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side), scale: scale, representationTypes: .thumbnail)
        // A race, first answer wins: a task group would wait for the slower one too.
        let first = FirstAnswer<CGImage?>()
        return await withCheckedContinuation { continuation in
            first.continuation = continuation
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
                first.answer(representation?.cgImage)
            }
            Task {
                try? await Task.sleep(for: Motion.thumbnailWait)
                first.answer(nil)
            }
        }
    }

    static let tooLargeCaption = String(localized: "Too large to show in 3D here. Open it in Facets to see it.", comment: "Quick Look: shown instead of a model too large to draw, under the picture the file carries if it has one")

    @MainActor
    static func load(_ url: URL) async throws -> PreviewContent {
        let (format, fits) = QuickLookLimits.check(url, for: .preview)
        var tooLarge = !fits
        #if DEBUG
        tooLarge = tooLarge || forceTooLarge
        #endif
        if !tooLarge {
            do {
                return .model(try await Task.detached(priority: .userInitiated) { try ModelLoader.load(url) }.value)
            } catch ModelError.tooLarge {}
        }
        return .tooLarge(picture: format == .threeMF ? ThreeMFReader.thumbnailImage(at: url) : nil)
    }
}

/// Resumes a continuation with whichever answer comes first, and ignores the rest.
private final class FirstAnswer<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    var continuation: CheckedContinuation<Value, Never>?

    func answer(_ value: Value) {
        lock.lock()
        let waiting = continuation
        continuation = nil
        lock.unlock()
        waiting?.resume(returning: value)
    }
}

#if DEBUG
/// Shows the too-large fallback whatever the file, for the Simulator, which sets no memory
/// limit. Set from the shell (`defaults write` in the App Group's container).
private var forceTooLarge: Bool {
    guard let group = Bundle.main.object(forInfoDictionaryKey: "FacetsAppGroup") as? String, !group.isEmpty else { return false }
    return UserDefaults(suiteName: group)?.bool(forKey: "debug.forceTooLarge") ?? false
}
#endif
