import Foundation

struct DiagnosisResult: Equatable {
    var total: Int
    var harmony: Int
    var size: Int
    var materialColor: Int
    var impression: Int
    /// Per-category basis, written for the AI STYLIST tone: frank, ratio-based.
    var harmonyReasons: [String] = []
    var sizeReasons: [String] = []
    var materialColorReasons: [String] = []
    var impressionReasons: [String] = []

    var allReasons: [(category: String, reasons: [String])] {
        [("顔との調和", harmonyReasons), ("サイズバランス", sizeReasons),
         ("カラー・素材の調和", materialColorReasons), ("希望する印象との一致", impressionReasons)]
    }

    /// The weakest category — where an improvement suggestion helps most.
    var weakestCategory: String {
        [("顔との調和", harmony), ("サイズバランス", size), ("カラー・素材の調和", materialColor), ("希望する印象との一致", impression)]
            .min(by: { $0.1 < $1.1 })!.0
    }
}

extension DiagnosisScoreCalculator {
    static let lowConfidenceThreshold = 0.6

    static func evaluate(metrics: FaceMetrics, design: EyewearDesign, desiredImpressions: [String]) -> DiagnosisResult {
        let s = calculate(metrics: metrics, design: design, desiredImpressions: desiredImpressions)
        var result = DiagnosisResult(total: s.total, harmony: s.harmony, size: s.size,
                                     materialColor: s.materialColor, impression: s.impression)

        if metrics.faceAspectRatio > 1.35 {
            result.harmonyReasons.append("顔の縦横比は \(String(format: "%.2f", metrics.faceAspectRatio)) と縦長寄りです。")
            result.harmonyReasons.append(["wellington", "boston", "crownPanto"].contains(design.baseShape)
                ? "縦幅のある形状が縦長感をやわらげ、バランスが取れています。"
                : "縦幅のあるウェリントン／ボストン系だと、縦長感がやわらぐ余地があります。")
        } else if metrics.jawTaperRatio > 0.82 {
            result.harmonyReasons.append("輪郭は顎まわりがしっかりしたタイプです（顎／頬比 \(String(format: "%.2f", metrics.jawTaperRatio))）。")
            result.harmonyReasons.append(["round", "oval", "boston"].contains(design.baseShape)
                ? "曲線的な形状が輪郭の強さをほどよく受け止めています。"
                : "直線の強い形状だと輪郭の強さと競合しやすい面があります。")
        } else {
            result.harmonyReasons.append("輪郭は標準的なバランスで、幅広い形状と合わせやすいタイプです。")
        }

        let ideal = metrics.pdRatio * 2.15
        let diff = design.frontPartWidthRatio - ideal
        result.sizeReasons.append("瞳孔間距離比 \(String(format: "%.2f", metrics.pdRatio)) に対する理想のフロント幅比は約 \(String(format: "%.2f", ideal)) です。")
        result.sizeReasons.append(abs(diff) < 0.02
            ? "現在のフロント幅は理想にほぼ一致しています。"
            : (diff > 0 ? "現在は理想よりやや広めです。幅を少し絞ると目元が締まります。"
                        : "現在は理想よりやや狭めです。幅を少し広げると安定感が出ます。"))

        if metrics.browToEyeRatio < 0.06 && design.rimThickness == "extraThick" {
            result.materialColorReasons.append("眉と目が近め（比 \(String(format: "%.2f", metrics.browToEyeRatio))）なため、極太リムだと目元が重く見えやすい組み合わせです。")
        } else {
            result.materialColorReasons.append("リムの太さと眉・目元の存在感のバランスは良好です。")
        }
        result.materialColorReasons.append("素材は \(design.material)、仕上げは \(design.finish) です。")

        if desiredImpressions.isEmpty {
            result.impressionReasons.append("希望する印象が未設定のため、この項目は標準評価です。設定すると提案の精度が上がります。")
        } else {
            result.impressionReasons.append("希望する印象「\(desiredImpressions.joined(separator: "、"))」との一致度を、形状・素材・リム構造の対応表で評価しています。")
        }
        return result
    }

    // MARK: - AI PICK selection

    struct ScoredCandidate {
        var id: UUID
        var result: DiagnosisResult
    }

    /// AI PICK: highest total; ties broken by impression, then harmony,
    /// then stable order (first candidate wins) so selection is deterministic.
    static func selectAIPick(from candidates: [ScoredCandidate]) -> UUID? {
        candidates.max(by: { a, b in
            if a.result.total != b.result.total { return a.result.total < b.result.total }
            if a.result.impression != b.result.impression { return a.result.impression < b.result.impression }
            return a.result.harmony < b.result.harmony
        })?.id
    }

    static func isLowConfidence(_ confidenceScore: Double) -> Bool {
        confidenceScore < lowConfidenceThreshold
    }

    /// Badge text for the AI PICK, switching under low confidence (spec).
    static func aiPickLabel(confidenceScore: Double) -> String {
        isLowConfidence(confidenceScore) ? "参考おすすめ（低信頼度）" : "AI PICK"
    }
}
