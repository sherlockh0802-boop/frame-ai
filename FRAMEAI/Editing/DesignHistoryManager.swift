import Foundation
import Observation

/// Undo/Redo history for the Try-On Studio. Max 30 steps (spec).
/// Usage: call `checkpoint(current)` BEFORE applying an edit; sliders call it
/// once when a drag starts (onEditingChanged), not on every value change.
@Observable
final class DesignHistoryManager {
    static let maxSteps = 30

    private(set) var undoStack: [EyewearDesignSnapshot] = []
    private(set) var redoStack: [EyewearDesignSnapshot] = []

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var undoCount: Int { undoStack.count }

    /// Records the state before an edit. A new edit invalidates the redo stack.
    func checkpoint(_ snapshot: EyewearDesignSnapshot) {
        if undoStack.last == snapshot { return }  // no-op edits don't consume steps
        undoStack.append(snapshot)
        if undoStack.count > Self.maxSteps { undoStack.removeFirst(undoStack.count - Self.maxSteps) }
        redoStack.removeAll()
    }

    /// Returns the snapshot to restore, or nil. `current` is pushed to redo.
    func undo(current: EyewearDesignSnapshot) -> EyewearDesignSnapshot? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(current)
        return previous
    }

    func redo(current: EyewearDesignSnapshot) -> EyewearDesignSnapshot? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(current)
        return next
    }

    func reset() {
        undoStack.removeAll()
        redoStack.removeAll()
    }
}
