import Foundation
import MeshKit

/// The canvas's VoiceOver words in the user's language, for the app and Quick Look
/// alike. Each has its own string catalog, so these are in both.
extension CanvasWords {
    static var localized: CanvasWords {
        var words = CanvasWords()
        words.turnLeft = String(localized: "Turn left", comment: "VoiceOver action on a 3D model")
        words.turnRight = String(localized: "Turn right", comment: "VoiceOver action on a 3D model")
        words.tiltUp = String(localized: "Tilt up", comment: "VoiceOver action on a 3D model")
        words.tiltDown = String(localized: "Tilt down", comment: "VoiceOver action on a 3D model")
        words.front = String(localized: "Front view", comment: "VoiceOver action on a 3D model")
        words.top = String(localized: "Top view", comment: "VoiceOver action on a 3D model")
        words.isometric = String(localized: "Isometric view", comment: "VoiceOver action on a 3D model")
        words.fit = String(localized: "Fit to Screen")
        words.touchHint = String(localized: "Touch the model directly to pick a point.", comment: "VoiceOver hint on a 3D model while a tool is open")
        return words
    }
}
