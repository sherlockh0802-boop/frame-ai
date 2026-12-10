import Foundation

enum MaterialFinishValidationError: LocalizedError, Equatable {
    case incompatible(material: EyewearMaterial, finish: EyewearFinish, reason: String)
    var errorDescription: String? {
        switch self {
        case let .incompatible(material, finish, reason):
            return "素材「\(material.rawValue)」と仕上げ「\(finish.rawValue)」は組み合わせできません。\(reason)"
        }
    }
}

enum MaterialFinishValidator {
    /// Incompatible combinations. Hairline is a brushed-metal finish, gloss/polish
    /// require a non-porous surface, and antique plating requires metal.
    static let incompatible: [(material: EyewearMaterial, finish: EyewearFinish, reason: String)] = [
        (.acetate, .hairline, "ヘアラインは金属表面の加工です。"),
        (.tr90, .hairline, "ヘアラインは金属表面の加工です。"),
        (.wood, .hairline, "ヘアラインは金属表面の加工です。"),
        (.wood, .gloss, "木材は多孔質のためグロス仕上げが均一になりません。"),
        (.wood, .polish, "木材は多孔質のためポリッシュ仕上げが均一になりません。"),
        (.acetate, .antique, "アンティークは金属へのメッキ／酸化仕上げです。"),
        (.tr90, .antique, "アンティークは金属へのメッキ／酸化仕上げです。"),
        (.wood, .antique, "アンティークは金属へのメッキ／酸化仕上げです。")
    ]

    static func validate(material: EyewearMaterial, finish: EyewearFinish) throws {
        if let hit = incompatible.first(where: { $0.material == material && $0.finish == finish }) {
            throw MaterialFinishValidationError.incompatible(material: material, finish: finish, reason: hit.reason)
        }
    }

    static func isCompatible(material: EyewearMaterial, finish: EyewearFinish) -> Bool {
        (try? validate(material: material, finish: finish)) != nil
    }

    /// Finishes the UI should offer for a given material (.combination allows all,
    /// because the metal part can carry the metal finishes).
    static func compatibleFinishes(for material: EyewearMaterial) -> [EyewearFinish] {
        EyewearFinish.allCases.filter { material == .combination || isCompatible(material: material, finish: $0) }
    }
}
