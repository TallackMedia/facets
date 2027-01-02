import Foundation

/// The drag a library card's place is empty for, if any, and that card. The system can
/// send a drag's "active" before its "initial", so a finished drag stays finished.
struct CardAbsence<DragID: Equatable> {
    private(set) var drag: DragID?
    private(set) var card: URL?
    private var finished: DragID?

    mutating func begin(_ id: DragID, card: URL) {
        guard id != finished else { return }
        drag = id
        self.card = card
    }

    mutating func end(_ id: DragID) {
        finished = id
        if id == drag { (drag, card) = (nil, nil) }
    }

    /// Dropped where nothing happens. The page hears at once; the drag's own end comes
    /// only after its picture has faded, most of a second later.
    mutating func callOff() {
        if let drag { end(drag) }
    }
}
