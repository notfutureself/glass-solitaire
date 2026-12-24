import Foundation

/// Unlimited undo and redo. Pushing a new move drops the redo branch.
public struct UndoRedoStack<Element: Codable & Sendable>: Codable, Sendable {
    public private(set) var undoStack: [Element]
    public private(set) var redoStack: [Element]

    public init() {
        undoStack = []
        redoStack = []
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }
    public var undoCount: Int { undoStack.count }
    public var redoCount: Int { redoStack.count }

    public mutating func push(_ element: Element) {
        undoStack.append(element)
        redoStack.removeAll(keepingCapacity: true)
    }

    @discardableResult
    public mutating func undo() -> Element? {
        guard let element = undoStack.popLast() else { return nil }
        redoStack.append(element)
        return element
    }

    @discardableResult
    public mutating func redo() -> Element? {
        guard let element = redoStack.popLast() else { return nil }
        undoStack.append(element)
        return element
    }

    public mutating func clear() {
        undoStack.removeAll(keepingCapacity: true)
        redoStack.removeAll(keepingCapacity: true)
    }
}

extension UndoRedoStack: Equatable where Element: Equatable {}
