import Foundation
import SwiftData

@Model
final class AIRecommendation {
    @Attribute(.unique) var id: UUID
    var direction: String  // RecommendationDirection.rawValue: BEST_MATCH / YOUR_STYLE / BALANCED
    var designId: UUID
    var totalScore: Int
    var harmonyScore: Int
    var sizeScore: Int
    var materialColorScore: Int
    var impressionScore: Int
    var stylistComment: String  // Written as "AI STYLIST" in the UI
    var isAIPick: Bool
    var createdAt: Date

    init(id: UUID = UUID(), direction: RecommendationDirection, designId: UUID,
         totalScore: Int, harmonyScore: Int, sizeScore: Int, materialColorScore: Int, impressionScore: Int,
         stylistComment: String, isAIPick: Bool = false, createdAt: Date = .now) {
        self.id = id; self.direction = direction.rawValue; self.designId = designId
        self.totalScore = totalScore; self.harmonyScore = harmonyScore; self.sizeScore = sizeScore
        self.materialColorScore = materialColorScore; self.impressionScore = impressionScore
        self.stylistComment = stylistComment; self.isAIPick = isAIPick; self.createdAt = createdAt
    }
}

@Model
final class CollectionItem {
    @Attribute(.unique) var id: UUID
    var designId: UUID
    var title: String
    var category: String
    var memo: String
    var renderImagePath: String  // Local path only
    var savedAt: Date

    // Phase 5 additions. All have defaults, so existing stores migrate
    // lightly (new properties with default values). Scores are 0 and the
    // comment is empty when an item was saved without a face analysis;
    // the UI displays that honestly as "未診断" rather than inventing values.
    var scoreTotal: Int = 0
    var scoreHarmony: Int = 0
    var scoreSize: Int = 0
    var scoreMaterialColor: Int = 0
    var scoreImpression: Int = 0
    var stylistComment: String = ""
    var sortOrder: Double = 0  // manual ordering in My Collection (lower first)

    init(id: UUID = UUID(), designId: UUID, title: String, category: String = "お気に入り",
         memo: String = "", renderImagePath: String = "", savedAt: Date = .now,
         scoreTotal: Int = 0, scoreHarmony: Int = 0, scoreSize: Int = 0,
         scoreMaterialColor: Int = 0, scoreImpression: Int = 0,
         stylistComment: String = "", sortOrder: Double = 0) {
        self.id = id; self.designId = designId; self.title = title; self.category = category
        self.memo = memo; self.renderImagePath = renderImagePath; self.savedAt = savedAt
        self.scoreTotal = scoreTotal; self.scoreHarmony = scoreHarmony; self.scoreSize = scoreSize
        self.scoreMaterialColor = scoreMaterialColor; self.scoreImpression = scoreImpression
        self.stylistComment = stylistComment; self.sortOrder = sortOrder
    }

    var hasScores: Bool { scoreTotal > 0 }
}

/// The comparison list (Phase 5). NOTE: contrary to the Phase 5 brief, no
/// ComparisonSet existed in Phases 1-4 — it is introduced here as a new
/// SwiftData entity (additive, lightweight migration). A single set is used:
/// up to 4 design ids, kept in user order, plus an optional pinned design.
@Model
final class ComparisonSet {
    @Attribute(.unique) var id: UUID
    var designIds: [UUID]
    var pinnedDesignId: UUID?
    var updatedAt: Date

    init(id: UUID = UUID(), designIds: [UUID] = [], pinnedDesignId: UUID? = nil, updatedAt: Date = .now) {
        self.id = id; self.designIds = designIds; self.pinnedDesignId = pinnedDesignId; self.updatedAt = updatedAt
    }

    static let maxItems = 4
}
