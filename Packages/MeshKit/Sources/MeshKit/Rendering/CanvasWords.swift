/// What VoiceOver says for a model canvas: its camera actions, and the hint while a tool
/// is open. English here, as all of MeshKit's names; whoever shows a canvas translates.
public struct CanvasWords: Equatable, Sendable {
    public var turnLeft = "Turn left"
    public var turnRight = "Turn right"
    public var tiltUp = "Tilt up"
    public var tiltDown = "Tilt down"
    public var front = "Front view"
    public var top = "Top view"
    public var isometric = "Isometric view"
    public var fit = "Fit to Screen"
    public var touchHint = "Touch the model directly to pick a point."

    public init() {}
}
