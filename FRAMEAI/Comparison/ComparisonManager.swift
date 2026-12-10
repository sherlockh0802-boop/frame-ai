import Foundation
import SwiftData

/// Operations on the single ComparisonSet. Pure logic (add/remove/move/pin)
/// is separated from persistence so it can be unit-tested without SwiftData.
enum ComparisonLogic {
    enum AddResult: Equatable {
        case added
        case alreadyPresent
        case full
    }

    static func add(_ designId: UUID, to ids: inout [UUID]) -> AddResult {
        if ids.contains(designId) { return .alreadyPresent }
        guard ids.count < ComparisonSet.maxItems else { return .full }
        ids.append(designId)
        return .added
    }

    static func remove(_ designId: UUID, from ids: inout [UUID], pinned: inout UUID?) {
        ids.removeAll { $0 == designId }
        if pinned == designId { pinned = ids.first }
    }

    static func move(_ ids: [UUID], from source: IndexSet, to destination: Int) -> [UUID] {
        var copy = ids
        copy.move(fromOffsets: source, toOffset: destination)
        return copy
    }

    /// The left (reference) slot: the pinned design if set and present,
    /// otherwise the first candidate.
    static func leftDesignId(ids: [UUID], pinned: UUID?) -> UUID? {
        if let pinned, ids.contains(pinned) { return pinned }
        return ids.first
    }

    /// The right slot candidates: everything except the left one, in order.
    static func rightDesignIds(ids: [UUID], pinned: UUID?) -> [UUID] {
        guard let left = leftDesignId(ids: ids, pinned: pinned) else { return [] }
        return ids.filter { $0 != left }
    }
}

@MainActor
enum ComparisonManager {
    /// Fetches the single set, creating it on first use.
    static func currentSet(in context: ModelContext, existing: [ComparisonSet]) -> ComparisonSet {
        if let set = existing.first { return set }
        let set = ComparisonSet()
        context.insert(set)
        try? context.save()
        return set
    }

    /// Adds a design from any screen. Returns a user-facing result message.
    @discardableResult
    static func add(designId: UUID, in context: ModelContext, existing: [ComparisonSet]) -> ComparisonLogic.AddResult {
        let set = currentSet(in: context, existing: existing)
        var ids = set.designIds
        let result = ComparisonLogic.add(designId, to: &ids)
        if result == .added {
            set.designIds = ids
            set.updatedAt = .now
            try? context.save()
        }
        return result
    }

    static func remove(designId: UUID, from set: ComparisonSet, in context: ModelContext) {
        var ids = set.designIds
        var pinned = set.pinnedDesignId
        ComparisonLogic.remove(designId, from: &ids, pinned: &pinned)
        set.designIds = ids
        set.pinnedDesignId = pinned
        set.updatedAt = .now
        try? context.save()
    }

    static func togglePin(designId: UUID, in set: ComparisonSet, in context: ModelContext) {
        set.pinnedDesignId = (set.pinnedDesignId == designId) ? nil : designId
        set.updatedAt = .now
        try? context.save()
    }

    static func reorder(_ set: ComparisonSet, from source: IndexSet, to destination: Int, in context: ModelContext) {
        set.designIds = ComparisonLogic.move(set.designIds, from: source, to: destination)
        set.updatedAt = .now
        try? context.save()
    }
}
