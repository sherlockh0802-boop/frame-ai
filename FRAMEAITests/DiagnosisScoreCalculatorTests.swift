import XCTest
@testable import FRAMEAI

final class DiagnosisScoreCalculatorTests: XCTestCase {
    private func metrics(aspect: Double = 1.2, jaw: Double = 0.7, pd: Double = 0.44, brow: Double = 0.10) -> FaceMetrics {
        FaceMetrics(leftPupil: CGPoint(x: 0.39, y: 0.42), rightPupil: CGPoint(x: 0.61, y: 0.42),
                    faceAspectRatio: aspect, jawTaperRatio: jaw, pdRatio: pd, browToEyeRatio: brow)
    }

    func testLongFaceWellingtonBeatsPlainBaselineOnHarmony() {
        let long = metrics(aspect: 1.45)
        let wellington = EyewearDesign(name: "w", baseShape: .wellington)
        let round = EyewearDesign(name: "r", baseShape: .round)
        let a = DiagnosisScoreCalculator.calculate(metrics: long, design: wellington, desiredImpressions: [])
        let b = DiagnosisScoreCalculator.calculate(metrics: long, design: round, desiredImpressions: [])
        XCTAssertGreaterThan(a.harmony, b.harmony)
    }

    func testHalfRimCountsViaRimTypeNotBaseShape() {
        let design = EyewearDesign(name: "h", baseShape: .square, rimType: .halfRim)
        let score = DiagnosisScoreCalculator.calculate(metrics: metrics(), design: design,
                                                       desiredImpressions: ["知的・スマート"])
        // square (+15) + halfRim (+7) = 92, capped logic: 70 + 22
        XCTAssertEqual(score.impression, 92)
    }

    func testAllScoresInRangeAndTotalIsAverage() {
        let design = EyewearDesign(name: "x", rimThickness: .extraThick)
        let s = DiagnosisScoreCalculator.calculate(metrics: metrics(brow: 0.03), design: design,
                                                   desiredImpressions: DesiredImpression.allLabels)
        for v in [s.total, s.harmony, s.size, s.materialColor, s.impression] {
            XCTAssertTrue((0...100).contains(v))
        }
        XCTAssertEqual(s.total, (s.harmony + s.size + s.materialColor + s.impression) / 4)
    }

    func testDerivedFrontWidthRatio() {
        let design = EyewearDesign(name: "d")
        XCTAssertEqual(design.frontPartWidthRatio, 133.0 / 140.0, accuracy: 0.001)
        var front = design.frontPart; front.widthAdjustment = 7; design.frontPart = front
        XCTAssertEqual(design.frontPartWidthRatio, 1.0, accuracy: 0.001)
    }
}
