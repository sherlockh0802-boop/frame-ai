import Foundation
import SwiftData

/// The initial 8 base-shape templates, seeded on first launch.
/// Templates are ordinary EyewearDesign rows identified by the
/// "（テンプレート）" name suffix — no schema flag was added in Phase 1.
/// Seeding is idempotent: a template whose name already exists is skipped,
/// so user edits / deletions of OTHER designs are never touched. (A deleted
/// template will be re-created on the next seed check; if that becomes
/// unwanted, add an explicit "seeded" marker in a later phase.)
// NOTE: deliberately NOT @MainActor — `templates` is a pure value factory
// also used from unit tests; the ModelContext-taking entry point
// (seedIfNeeded) is only ever called from MainActor view contexts.
enum EyewearSeedData {
    static let templateSuffix = "（テンプレート）"

    static func isTemplate(_ design: EyewearDesign) -> Bool {
        design.name.hasSuffix(templateSuffix)
    }

    static var templates: [EyewearDesign] {
        [
            EyewearDesign(name: "ウェリントン\(templateSuffix)", baseShape: .wellington,
                          material: .acetate, colorHex: "#1A1A1A", finish: .gloss, pattern: .none),
            EyewearDesign(name: "ボストン\(templateSuffix)", baseShape: .boston,
                          material: .acetate, colorHex: "#5B3A29", finish: .gloss, pattern: .tortoiseshell, patternIntensity: 0.8),
            EyewearDesign(name: "ラウンド\(templateSuffix)", baseShape: .round,
                          material: .titanium, colorHex: "#8C8C8C", finish: .matte),
            EyewearDesign(name: "スクエア\(templateSuffix)", baseShape: .square,
                          material: .acetate, colorHex: "#22252B", finish: .matte),
            EyewearDesign(name: "オーバル\(templateSuffix)", baseShape: .oval,
                          material: .stainless, colorHex: "#B08D57", finish: .polish),
            EyewearDesign(name: "フォックス\(templateSuffix)", baseShape: .fox,
                          material: .acetate, colorHex: "#7A1F2B", finish: .gloss),
            EyewearDesign(name: "ブロー\(templateSuffix)", baseShape: .brow,
                          rimType: .halfRim, material: .combination, colorHex: "#2B2B2B", finish: .satin),
            EyewearDesign(name: "クラウンパント\(templateSuffix)", baseShape: .crownPanto,
                          material: .acetate, colorHex: "#3E5C4B", finish: .gloss, pattern: .marble, patternIntensity: 0.5)
        ]
    }

    /// Inserts any missing templates. Returns how many were inserted.
    @discardableResult
    static func seedIfNeeded(in context: ModelContext, existing: [EyewearDesign]) -> Int {
        let existingNames = Set(existing.map(\.name))
        var inserted = 0
        for template in templates where !existingNames.contains(template.name) {
            // Seed data must itself pass the material x finish validation.
            guard (try? template.validate()) != nil else { continue }
            context.insert(template)
            inserted += 1
        }
        if inserted > 0 { try? context.save() }
        return inserted
    }
}
