import Foundation
import SwiftData

@MainActor
enum ConsentService {
    /// Creates the initial all-OFF record at guest start. No-op if any record exists.
    @discardableResult
    static func ensureInitialRecord(in context: ModelContext, existing: [ConsentRecord]) -> ConsentRecord {
        if let latest = ConsentRecord.latest(from: existing) { return latest }
        let record = ConsentRecord(cloudSyncConsent: false, cloudAIConsent: false)
        context.insert(record)
        try? context.save()
        return record
    }

    /// Records a toggle change as a new history row. Existing rows are never mutated,
    /// so turning a consent OFF later does not erase the fact it was once ON.
    @discardableResult
    static func recordChange(in context: ModelContext, cloudSyncConsent: Bool, cloudAIConsent: Bool) -> ConsentRecord {
        let record = ConsentRecord(cloudSyncConsent: cloudSyncConsent, cloudAIConsent: cloudAIConsent)
        context.insert(record)
        try? context.save()
        return record
    }
}
