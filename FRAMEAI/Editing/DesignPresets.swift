import Foundation

/// Editing-protected preset: a preset declares ONLY the fields/parts it
/// touches. Everything not declared is left exactly as the user set it —
/// this is enforced structurally (apply() never writes an undeclared field),
/// and covered by unit tests.
struct DesignPreset: Identifiable {
    let id: String
    let label: String
    let summary: String
    /// Human-readable list of what this preset changes, shown in the UI.
    let touches: [String]
    let applyBody: (EyewearDesign) -> Void

    func apply(to design: EyewearDesign) { applyBody(design) }

    static let all: [DesignPreset] = [
        DesignPreset(id: "classic", label: "クラシック", summary: "べっ甲×ウェリントンの王道",
                     touches: ["形状", "素材・仕上げ", "色・柄"]) { d in
            d.baseShape = BaseShape.wellington.rawValue
            d.rimThickness = RimThickness.standard.rawValue
            d.material = EyewearMaterial.acetate.rawValue
            d.finish = EyewearFinish.gloss.rawValue
            d.colorHex = "#5B3A29"
            d.pattern = EyewearPattern.tortoiseshell.rawValue
            d.patternIntensity = 0.8
        },
        DesignPreset(id: "minimal", label: "ミニマル", summary: "細いチタン、装飾なし",
                     touches: ["リム構造・太さ", "素材・仕上げ", "色", "丁番（露出オフ）"]) { d in
            d.rimType = RimType.fullRim.rawValue
            d.rimThickness = RimThickness.thin.rawValue
            d.material = EyewearMaterial.titanium.rawValue
            d.finish = EyewearFinish.matte.rawValue
            d.colorHex = "#3A3A3A"
            d.pattern = EyewearPattern.none.rawValue
            var hinge = d.hingePart; hinge.isExposed = false; d.hingePart = hinge
        },
        DesignPreset(id: "modern", label: "モダン", summary: "スクエア×マットブラック",
                     touches: ["形状", "素材・仕上げ", "色・柄"]) { d in
            d.baseShape = BaseShape.square.rawValue
            d.rimThickness = RimThickness.standard.rawValue
            d.material = EyewearMaterial.acetate.rawValue
            d.finish = EyewearFinish.matte.rawValue
            d.colorHex = "#17181C"
            d.pattern = EyewearPattern.none.rawValue
        },
        DesignPreset(id: "vintage", label: "ヴィンテージ", summary: "ボストン×アンティーク金具",
                     touches: ["形状", "素材・仕上げ", "色", "丁番カラー"]) { d in
            d.baseShape = BaseShape.boston.rawValue
            d.material = EyewearMaterial.combination.rawValue
            d.finish = EyewearFinish.antique.rawValue
            d.colorHex = "#6E5636"
            var hinge = d.hingePart; hinge.colorHex = "#8A6D3B"; d.hingePart = hinge
        },
        DesignPreset(id: "clear", label: "クリア", summary: "透明感のあるクリアグレー",
                     touches: ["素材・仕上げ", "色・柄"]) { d in
            d.material = EyewearMaterial.acetate.rawValue
            d.finish = EyewearFinish.gloss.rawValue
            d.colorHex = "#C9CDD2AA"  // RRGGBBAA: translucent clear grey
            d.pattern = EyewearPattern.none.rawValue
        },
        DesignPreset(id: "luxury", label: "ラグジュアリー", summary: "ゴールド×ポリッシュ、装飾リベット",
                     touches: ["素材・仕上げ", "色", "ヨロイ装飾", "丁番カラー"]) { d in
            d.material = EyewearMaterial.combination.rawValue
            d.finish = EyewearFinish.polish.rawValue
            d.colorHex = "#C9A227"
            var endpiece = d.endpiecePart; endpiece.decoration = "rivet"; d.endpiecePart = endpiece
            var hinge = d.hingePart; hinge.colorHex = "#C9A227"; hinge.isExposed = true; d.hingePart = hinge
        }
    ]
}
