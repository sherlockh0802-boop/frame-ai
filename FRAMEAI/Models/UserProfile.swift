import Foundation
import SwiftData

@Model
final class UserProfile {
    @Attribute(.unique) var id: UUID
    var isGuest: Bool
    var desiredImpressions: [String]
    var createdAt: Date
    /// Phase 6: Sign in with Apple user identifier once linked (default ""
    /// while guest — additive property, lightweight migration).
    var accountId: String = ""

    init(id: UUID = UUID(), isGuest: Bool = true, desiredImpressions: [String] = [], createdAt: Date = .now) {
        self.id = id
        self.isGuest = isGuest
        self.desiredImpressions = Array(desiredImpressions.prefix(DesiredImpression.maxSelection))
        self.createdAt = createdAt
    }

    /// Returns false (and changes nothing) when a 4th impression would exceed the limit.
    @discardableResult
    func setDesiredImpressions(_ newValue: [String]) -> Bool {
        let valid = newValue.filter { DesiredImpression.allLabels.contains($0) }
        guard valid.count <= DesiredImpression.maxSelection else { return false }
        desiredImpressions = valid.reduce(into: [String]()) { result, label in
            if !result.contains(label) { result.append(label) }
        }
        return true
    }
}
