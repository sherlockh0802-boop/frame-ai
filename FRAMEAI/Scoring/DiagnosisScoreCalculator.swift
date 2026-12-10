import Foundation

struct DiagnosisScoreCalculator {

    static func calculate(metrics: FaceMetrics, design: EyewearDesign, desiredImpressions: [String])
        -> (total: Int, harmony: Int, size: Int, materialColor: Int, impression: Int) {

        // 1. Harmony (25%): face contour vs. frame shape contrast
        var harmony = 75.0
        if metrics.faceAspectRatio > 1.35 && ["wellington", "boston", "crownPanto"].contains(design.baseShape) {
            harmony += 18.0  // long face: shapes with vertical depth
        } else if metrics.jawTaperRatio > 0.82 && ["round", "oval", "boston"].contains(design.baseShape) {
            harmony += 18.0  // round/base contour: curved shapes
        }

        // 2. Size balance (25%): pupil distance vs. front width
        // NOTE: frontPartWidthRatio is a DERIVED value (see EyewearDesign+Derived.swift);
        // the original draft referenced a stored property that does not exist in Phase 1.
        let idealWidthRatio = metrics.pdRatio * 2.15
        let widthDiff = abs(design.frontPartWidthRatio - idealWidthRatio)
        let size = max(40.0, min(100.0, 100.0 - (widthDiff * 250.0)))

        // 3. Material / color (25%): rim thickness vs. brow-eye presence
        var materialColor = 80.0
        if metrics.browToEyeRatio < 0.06 && design.rimThickness == "extraThick" {
            materialColor -= 15.0  // brows close to eyes + extra-thick rim reads too heavy
        } else {
            materialColor += 10.0
        }

        // 4. Desired impression (25%): tag-to-design mapping.
        // FIXED from the original draft:
        // - "halfRim" was compared against baseShape, where it can never occur;
        //   it is a rimType, so it is checked against design.rimType.
        // - Only 3 of the 8 impression tags were mapped; the table below covers all 8.
        // - Bonuses are capped (+25) so stacking tags cannot saturate every design to 100.
        var impressionBonus = 0.0
        for tag in desiredImpressions {
            switch tag {
            case "知的・スマート":
                if ["square", "wellington"].contains(design.baseShape) { impressionBonus += 15 }
                if design.rimType == "halfRim" { impressionBonus += 7 }
            case "優しい・親しみやすい":
                if ["boston", "round", "oval"].contains(design.baseShape) { impressionBonus += 22 }
            case "洗練・都会的":
                if ["titanium", "betaTitanium"].contains(design.material) { impressionBonus += 15 }
                if design.baseShape == "fox" { impressionBonus += 7 }
            case "信頼感・誠実":
                if ["wellington", "square"].contains(design.baseShape) && design.rimThickness != "thin" { impressionBonus += 18 }
            case "個性的・クリエイティブ":
                if ["fox", "round"].contains(design.baseShape) || design.pattern != "none" { impressionBonus += 18 }
            case "軽やか・ナチュラル":
                if design.rimType == "rimless" || design.material == "tr90" || design.rimThickness == "thin" { impressionBonus += 18 }
            case "力強い・存在感":
                if ["extraThick", "thick"].contains(design.rimThickness) { impressionBonus += 18 }
            case "クラシック・上品":
                if ["crownPanto", "boston", "brow"].contains(design.baseShape) { impressionBonus += 18 }
            default:
                break
            }
        }
        let impression = 70.0 + min(impressionBonus, 25.0)

        let h = Int(min(100, max(0, harmony)))
        let s = Int(min(100, max(0, size)))
        let m = Int(min(100, max(0, materialColor)))
        let i = Int(min(100, max(0, impression)))
        let total = (h + s + m + i) / 4
        return (total, h, s, m, i)
    }
}
