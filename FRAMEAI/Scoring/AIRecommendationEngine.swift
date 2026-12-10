import Foundation
import SwiftData

struct GeneratedProposal {
    var direction: RecommendationDirection
    var design: EyewearDesign          // detached working design (not yet inserted)
    var result: DiagnosisResult
    var reason: String
    /// Diversity key: baseShape + rimType + material + colour must be unique across a set.
    var diversityKey: String { "\(design.baseShape)|\(design.rimType)|\(design.material)|\(design.colorHex)" }
}

/// Generates the 3 directions x 2 proposals set.
/// Deterministic: the candidate pool is built in a fixed order and ranked by
/// fixed keys, so the same analysis always yields the same 6 proposals
/// (regeneration changes results only when inputs or exclusions change —
/// plus an explicit rotation seed for the per-direction regeneration button).
enum AIRecommendationEngine {

    struct VariantCombo {
        var material: EyewearMaterial
        var finish: EyewearFinish
        var colorHex: String
        var pattern: EyewearPattern = .none
        var patternIntensity: Double = 0
        var rimType: RimType = .fullRim
        var rimThickness: RimThickness = .standard
    }

    /// Curated, validation-safe combos (every pair passes MaterialFinishValidator).
    static let variantPool: [VariantCombo] = [
        VariantCombo(material: .acetate, finish: .gloss, colorHex: "#1A1A1A"),
        VariantCombo(material: .acetate, finish: .gloss, colorHex: "#5B3A29", pattern: .tortoiseshell, patternIntensity: 0.8),
        VariantCombo(material: .titanium, finish: .matte, colorHex: "#8C8C8C", rimThickness: .thin),
        VariantCombo(material: .combination, finish: .polish, colorHex: "#C9A227"),
        VariantCombo(material: .tr90, finish: .matte, colorHex: "#22304A", rimThickness: .thin),
        VariantCombo(material: .wood, finish: .satin, colorHex: "#6E4B2A", pattern: .woodgrain, patternIntensity: 0.6),
        VariantCombo(material: .stainless, finish: .hairline, colorHex: "#B9BDC4", rimType: .halfRim, rimThickness: .thin),
        VariantCombo(material: .acetate, finish: .matte, colorHex: "#3E5C4B", pattern: .marble, patternIntensity: 0.5, rimThickness: .thick)
    ]

    /// The full candidate pool: 8 shapes x 8 combos = 64 detached designs.
    static func candidatePool() -> [EyewearDesign] {
        var pool: [EyewearDesign] = []
        for shape in BaseShape.allCases {
            for combo in variantPool {
                let design = EyewearDesign(
                    name: "候補 \(shape.label)",
                    baseShape: shape, rimType: combo.rimType, rimThickness: combo.rimThickness,
                    material: combo.material, colorHex: combo.colorHex, finish: combo.finish,
                    pattern: combo.pattern, patternIntensity: combo.patternIntensity)
                pool.append(design)
            }
        }
        return pool
    }

    /// Ranking key per direction (higher is better).
    static func rank(of result: DiagnosisResult, for direction: RecommendationDirection) -> Double {
        switch direction {
        case .bestMatch:
            return Double(result.harmony + result.size) * 10 + Double(result.total)
        case .yourStyle:
            return Double(result.impression) * 10 + Double(result.total)
        case .balanced:
            // Rewards a high total AND a small harmony/impression gap.
            return Double(result.total) * 10 - Double(abs(result.harmony - result.impression)) * 2
        }
    }

    /// Generates 2 proposals for one direction, skipping any diversity key in
    /// `excludingKeys` (used to keep a regenerated section distinct from the
    /// sections that are being preserved). `rotation` shifts combo assignment
    /// so a regeneration with identical inputs still offers fresh variants.
    static func generate(direction: RecommendationDirection, metrics: FaceMetrics,
                         desiredImpressions: [String], excludingKeys: Set<String> = [],
                         rotation: Int = 0) -> [GeneratedProposal] {
        var pool = candidatePool()
        if rotation > 0 {
            // Rotate combos within each shape group for regeneration variety.
            var rotated: [EyewearDesign] = []
            for shape in BaseShape.allCases {
                let group = Array(pool.filter { $0.baseShapeValue == shape })
                let shift = rotation % max(1, group.count)
                rotated += Array(group[shift...]) + Array(group[..<shift])
            }
            pool = rotated
        }
        let scored = pool.map { design -> (design: EyewearDesign, result: DiagnosisResult) in
            (design, DiagnosisScoreCalculator.evaluate(metrics: metrics, design: design, desiredImpressions: desiredImpressions))
        }
        let ranked = scored.sorted { a, b in
            let ra = rank(of: a.result, for: direction), rb = rank(of: b.result, for: direction)
            if ra != rb { return ra > rb }
            return a.design.baseShape < b.design.baseShape  // deterministic tie-break
        }
        var chosen: [GeneratedProposal] = []
        var usedKeys = excludingKeys
        var usedShapes = Set<String>()
        for entry in ranked where chosen.count < 2 {
            let key = "\(entry.design.baseShape)|\(entry.design.rimType)|\(entry.design.material)|\(entry.design.colorHex)"
            // Diversity: no duplicate combination anywhere, and no duplicate
            // base shape inside the same direction.
            guard !usedKeys.contains(key), !usedShapes.contains(entry.design.baseShape) else { continue }
            usedKeys.insert(key)
            usedShapes.insert(entry.design.baseShape)
            entry.design.name = proposalName(direction: direction, design: entry.design)
            chosen.append(GeneratedProposal(
                direction: direction, design: entry.design, result: entry.result,
                reason: reasonText(direction: direction, metrics: metrics, design: entry.design, result: entry.result)))
        }
        return chosen
    }

    /// Generates the full set of 6, threading the diversity keys across directions.
    static func generateAll(metrics: FaceMetrics, desiredImpressions: [String], rotation: Int = 0) -> [GeneratedProposal] {
        var all: [GeneratedProposal] = []
        var keys = Set<String>()
        for direction in [RecommendationDirection.bestMatch, .yourStyle, .balanced] {
            let proposals = generate(direction: direction, metrics: metrics,
                                     desiredImpressions: desiredImpressions,
                                     excludingKeys: keys, rotation: rotation)
            keys.formUnion(proposals.map(\.diversityKey))
            all += proposals
        }
        return all
    }

    /// Marks the AI PICK inside a generated set and returns the picked design id.
    static func pickAIPick(in proposals: [GeneratedProposal]) -> UUID? {
        DiagnosisScoreCalculator.selectAIPick(from: proposals.map {
            DiagnosisScoreCalculator.ScoredCandidate(id: $0.design.id, result: $0.result)
        })
    }

    static func proposalName(direction: RecommendationDirection, design: EyewearDesign) -> String {
        let directionLabel: String
        switch direction {
        case .bestMatch: directionLabel = "BEST MATCH"
        case .yourStyle: directionLabel = "YOUR STYLE"
        case .balanced: directionLabel = "BALANCED"
        }
        return "提案（\(directionLabel)）：\(design.baseShapeValue.label)"
    }

    static func reasonText(direction: RecommendationDirection, metrics: FaceMetrics,
                           design: EyewearDesign, result: DiagnosisResult) -> String {
        switch direction {
        case .bestMatch:
            return "顔との調和 \(result.harmony)点・サイズ \(result.size)点を最優先した案です。\(result.harmonyReasons.last ?? "")"
        case .yourStyle:
            return "希望する印象との一致 \(result.impression)点を最優先した案です。\(result.impressionReasons.last ?? "")"
        case .balanced:
            return "調和 \(result.harmony)点と印象 \(result.impression)点の両立を狙った案です。総合 \(result.total)点。"
        }
    }
}

/// Persistence for generated sets. Regeneration NEVER deletes or mutates
/// existing designs or recommendations: a new set is simply inserted with a
/// new timestamp, and older sets remain available in the history.
/// Favourited designs (CollectionItem) are therefore structurally safe.
@MainActor
enum RecommendationPersistence {
    /// Inserts the proposals' designs + AIRecommendation rows as one batch
    /// (shared createdAt). Returns the batch date.
    @discardableResult
    static func recordBatch(_ proposals: [GeneratedProposal], aiPickId: UUID?,
                            in context: ModelContext) -> Date {
        let batchDate = Date()
        for proposal in proposals {
            context.insert(proposal.design)
            let isPick = proposal.design.id == aiPickId
            let comment = isPick
                ? "AI STYLIST の選定：6案の中で総合点が最も高かった案です。" + proposal.reason
                : proposal.reason
            context.insert(AIRecommendation(
                direction: proposal.direction, designId: proposal.design.id,
                totalScore: proposal.result.total, harmonyScore: proposal.result.harmony,
                sizeScore: proposal.result.size, materialColorScore: proposal.result.materialColor,
                impressionScore: proposal.result.impression,
                stylistComment: comment, isAIPick: isPick, createdAt: batchDate))
        }
        try? context.save()
        return batchDate
    }

    /// Groups recommendations into batches by their shared createdAt
    /// (within 5 seconds), newest first.
    static func batches(from recommendations: [AIRecommendation]) -> [[AIRecommendation]] {
        let sorted = recommendations.sorted { $0.createdAt > $1.createdAt }
        var groups: [[AIRecommendation]] = []
        for rec in sorted {
            if let last = groups.last, let anchor = last.first,
               abs(anchor.createdAt.timeIntervalSince(rec.createdAt)) <= 5 {
                groups[groups.count - 1].append(rec)
            } else {
                groups.append([rec])
            }
        }
        return groups
    }
}
