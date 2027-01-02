/// The drag a card's place is empty for, if any. The system can send a drag's "active"
/// before its "initial", so a finished drag stays finished.
struct CardAbsence<DragID: Equatable> {
    private(set) var drag: DragID?
    private var finished: DragID?

    mutating func begin(_ id: DragID) {
        if id != finished { drag = id }
    }

    mutating func end(_ id: DragID) {
        finished = id
        if id == drag { drag = nil }
    }
}
