import Foundation

/// AI STYLIST comparison commentary for the two designs currently on screen
/// in Compare Studio. Local rule-based logic (used whenever cloud consent is
/// OFF, and as the fallback otherwise): differences, each side's strengths,
/// and fit with the user's desired impressions — all from stored parameters
/// and scores, never from the photo.
enum ComparisonStylist {
    static func differences(between a: EyewearDesign, and b: EyewearDesign) -> [String] {
        var diffs: [String] = []
        if a.baseShape != b.baseShape { diffs.append("形状：\(a.baseShapeValue.label) vs \(b.baseShapeValue.label)") }
        if a.rimType != b.rimType { diffs.append("リム構造：\(a.rimType) vs \(b.rimType)") }
        if a.rimThickness != b.rimThickness { diffs.append("リムの太さ：\(a.rimThickness) vs \(b.rimThickness)") }
        if a.material != b.material { diffs.append("素材：\(a.material) vs \(b.material)") }
        if a.colorHex != b.colorHex { diffs.append("カラーが異なります") }
        if a.finish != b.finish { diffs.append("仕上げ：\(a.finish) vs \(b.finish)") }
        if a.pattern != b.pattern { diffs.append("柄：\(a.pattern) vs \(b.pattern)") }
        let widthDiff = a.frontPart.widthAdjustment - b.frontPart.widthAdjustment
        if abs(widthDiff) >= 0.5 { diffs.append("フロント幅の調整が \(String(format: "%.1f", abs(widthDiff))) mm 違います") }
        if a.lensColor != b.lensColor || a.lensOpacity != b.lensOpacity {
            diffs.append("レンズ：\(a.lensColor)（濃度 \(Int(a.lensOpacity * 100))%）vs \(b.lensColor)（濃度 \(Int(b.lensOpacity * 100))%）")
        }
        return diffs.isEmpty ? ["パラメータ上の違いはほとんどありません。質感の差は拡大表示で確認してください。"] : diffs
    }

    static func commentary(a: EyewearDesign, b: EyewearDesign,
                           resultA: DiagnosisResult?, resultB: DiagnosisResult?,
                           desiredImpressions: [String]) -> String {
        var lines: [String] = []
        lines.append("AI STYLIST です。この2案の主な違いはここです。")
        for diff in differences(between: a, and: b).prefix(4) {
            lines.append("・\(diff)")
        }
        if let resultA, let resultB {
            let stronger = resultA.total >= resultB.total ? ("左", resultA, resultB) : ("右", resultB, resultA)
            lines.append("総合点では\(stronger.0)の案が \(stronger.1.total)点で、もう一方（\(stronger.2.total)点）を上回っています。点が伸び悩んでいる側の弱点は「\(stronger.2.weakestCategory)」です。")
            lines.append("左の長所は「\(resultA.allReasons.max(by: { score($0.category, resultA) < score($1.category, resultA) })!.category)」、右の長所は「\(resultB.allReasons.max(by: { score($0.category, resultB) < score($1.category, resultB) })!.category)」です。")
            if !desiredImpressions.isEmpty {
                let better = resultA.impression >= resultB.impression ? "左" : "右"
                lines.append("希望する印象「\(desiredImpressions.joined(separator: "、"))」との一致は、\(better)の案がやや高めです（左 \(resultA.impression)点／右 \(resultB.impression)点）。")
            }
        } else {
            lines.append("顔分析がないためスコア比較はできません。形状と質感の違いで選んでください。")
        }
        return lines.joined(separator: "\n")
    }

    private static func score(_ category: String, _ r: DiagnosisResult) -> Int {
        switch category {
        case "顔との調和": return r.harmony
        case "サイズバランス": return r.size
        case "カラー・素材の調和": return r.materialColor
        default: return r.impression
        }
    }
}
