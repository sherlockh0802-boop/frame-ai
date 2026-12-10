import Foundation
import SwiftData

/// One row per consent state. A toggle change inserts a NEW row instead of
/// overwriting, so the full history is preserved. The newest row is the current state.
@Model
final class ConsentRecord {
    @Attribute(.unique) var id: UUID
    var cloudSyncConsent: Bool   // default false
    var cloudAIConsent: Bool     // default false
    var updatedAt: Date
    var consentVersion: String

    init(id: UUID = UUID(), cloudSyncConsent: Bool = false, cloudAIConsent: Bool = false,
         updatedAt: Date = .now, consentVersion: String = ConsentRecord.currentVersion) {
        self.id = id; self.cloudSyncConsent = cloudSyncConsent; self.cloudAIConsent = cloudAIConsent
        self.updatedAt = updatedAt; self.consentVersion = consentVersion
    }

    static let currentVersion = "1.0"
    static func latest(from records: [ConsentRecord]) -> ConsentRecord? {
        records.max(by: { $0.updatedAt < $1.updatedAt })
    }
}
