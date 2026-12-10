import XCTest
@testable import FRAMEAI

final class Phase4Tests: XCTestCase {
    private func metrics(aspect: Double = 1.45, jaw: Double = 0.7, pd: Double = 0.44, brow: Double = 0.10) -> FaceMetrics {
        FaceMetrics(leftPupil: CGPoint(x: 0.39, y: 0.42), rightPupil: CGPoint(x: 0.61, y: 0.42),
                    faceAspectRatio: aspect, jawTaperRatio: jaw, pdRatio: pd, browToEyeRatio: brow)
    }

    // MARK: Six proposals: 3 directions x 2, fully diverse combinations
    func testGenerateAllProducesSixDiverseProposals() {
        let proposals = AIRecommendationEngine.generateAll(metrics: metrics(),
                                                           desiredImpressions: ["知的・スマート", "洗練・都会的"])
        XCTAssertEqual(proposals.count, 6)
        for direction in [RecommendationDirection.bestMatch, .yourStyle, .balanced] {
            XCTAssertEqual(proposals.filter { $0.direction == direction }.count, 2, "direction \(direction)")
        }
        let keys = proposals.map(\.diversityKey)
        XCTAssertEqual(Set(keys).count, 6, "all 6 combinations (shape/rim/material/colour) must differ")
        let shapesPerDirection = Dictionary(grouping: proposals, by: { $0.direction })
            .mapValues { Set($0.map { $0.design.baseShape }).count }
        XCTAssertTrue(shapesPerDirection.values.allSatisfy { $0 == 2 }, "no duplicate shape inside a direction")
        for proposal in proposals {
            XCTAssertNoThrow(try proposal.design.validate())
        }
    }

    // MARK: Per-direction regeneration respects kept sections' keys
    func testPartialRegenerationExcludesKeptKeys() {
        let all = AIRecommendationEngine.generateAll(metrics: metrics(), desiredImpressions: [])
        let keptKeys = Set(all.filter { $0.direction != .bestMatch }.map(\.diversityKey))
        let regenerated = AIRecommendationEngine.generate(direction: .bestMatch, metrics: metrics(),
                                                          desiredImpressions: [], excludingKeys: keptKeys, rotation: 1)
        XCTAssertEqual(regenerated.count, 2)
        for proposal in regenerated {
            XCTAssertFalse(keptKeys.contains(proposal.diversityKey))
        }
    }

    // MARK: AI PICK tie-breaking: total -> impression -> harmony
    func testAIPickTieBreaking() {
        func candidate(_ id: UUID, total: Int, impression: Int, harmony: Int) -> DiagnosisScoreCalculator.ScoredCandidate {
            .init(id: id, result: DiagnosisResult(total: total, harmony: harmony, size: 50,
                                                  materialColor: 50, impression: impression))
        }
        let a = UUID(), b = UUID(), c = UUID()
        // b and c tie on total; c wins on impression
        let pick1 = DiagnosisScoreCalculator.selectAIPick(from: [candidate(a, total: 80, impression: 90, harmony: 90),
                                                                 candidate(b, total: 85, impression: 70, harmony: 95),
                                                                 candidate(c, total: 85, impression: 88, harmony: 60)])
        XCTAssertEqual(pick1, c)
        // total + impression tie -> harmony wins
        let pick2 = DiagnosisScoreCalculator.selectAIPick(from: [candidate(a, total: 85, impression: 80, harmony: 70),
                                                                 candidate(b, total: 85, impression: 80, harmony: 92)])
        XCTAssertEqual(pick2, b)
    }

    func testLowConfidenceLabel() {
        XCTAssertEqual(DiagnosisScoreCalculator.aiPickLabel(confidenceScore: 0.9), "AI PICK")
        XCTAssertEqual(DiagnosisScoreCalculator.aiPickLabel(confidenceScore: 0.5), "参考おすすめ（低信頼度）")
    }

    // MARK: Local stylist: size improvement moves width toward the ideal
    func testSizeImprovementSuggestion() {
        // pdRatio 0.52 -> ideal width ratio 1.118, far above the default design's 0.95
        let m = metrics(pd: 0.52)
        let design = EyewearDesign(name: "t")
        let result = DiagnosisScoreCalculator.evaluate(metrics: m, design: design, desiredImpressions: [])
        let suggestions = LocalStylistEngine.improvements(metrics: m, design: design, result: result, desiredImpressions: [])
        let sizeFix = suggestions.first(where: { $0.changes.contains { $0.target == "front.widthAdjustment" } })
        XCTAssertNotNil(sizeFix)
        // Applying it must not touch anything except the front part
        let before = EyewearDesignSnapshot(design)
        ImprovementApplier.apply(sizeFix!, to: design)
        let after = EyewearDesignSnapshot(design)
        XCTAssertNotEqual(before.frontPartData, after.frontPartData)
        XCTAssertEqual(before.bridgePartData, after.bridgePartData)
        XCTAssertEqual(before.material, after.material)
    }

    func testMaterialImprovementKeepsFinishCompatible() {
        let m = metrics()
        let design = EyewearDesign(name: "t", material: .wood, finish: .satin)
        let suggestion = ImprovementSuggestion(title: "t", detail: "d",
            changes: [ParameterChange(target: "material", label: "素材：チタン", stringValue: "titanium")])
        ImprovementApplier.apply(suggestion, to: design)
        XCTAssertEqual(design.materialValue, .titanium)
        XCTAssertNoThrow(try design.validate())
    }

    // MARK: Consent gate: no consent -> local source even with a client present
    func testConsentGateBlocksCloud() async {
        final class SpyClient: CloudAIStylistClient {
            var called = false
            func fetchCommentary(payload: CloudStylistPayload) async throws -> String { called = true; return "cloud" }
        }
        let spy = SpyClient()
        let service = AIStylistService(cloudClient: spy)
        let design = EyewearDesign(name: "t")
        let result = DiagnosisScoreCalculator.evaluate(metrics: metrics(), design: design, desiredImpressions: [])
        let output = await service.commentary(metrics: metrics(), design: design, result: result,
                                              desiredImpressions: [], cloudAIConsent: false)
        XCTAssertFalse(spy.called, "cloud client must not be called without consent")
        XCTAssertEqual(output.source, .local)
    }

    func testCloudFailureFallsBackToLocal() async {
        struct FailingClient: CloudAIStylistClient {
            func fetchCommentary(payload: CloudStylistPayload) async throws -> String { throw CloudAIError.http(500) }
        }
        let service = AIStylistService(cloudClient: FailingClient())
        let design = EyewearDesign(name: "t")
        let result = DiagnosisScoreCalculator.evaluate(metrics: metrics(), design: design, desiredImpressions: [])
        let output = await service.commentary(metrics: metrics(), design: design, result: result,
                                              desiredImpressions: [], cloudAIConsent: true)
        XCTAssertEqual(output.source, .cloudFallback)
        XCTAssertTrue(output.text.contains("AI STYLIST"))
    }
}
