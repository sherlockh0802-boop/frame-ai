import XCTest
import UIKit
@testable import FRAMEAI

final class Phase2Tests: XCTestCase {

    // MARK: Seed data
    func testSeedTemplatesCoverAllEightShapes() {
        let shapes = Set(EyewearSeedData.templates.map(\.baseShapeValue))
        XCTAssertEqual(shapes, Set(BaseShape.allCases))
        XCTAssertEqual(EyewearSeedData.templates.count, 8)
        for template in EyewearSeedData.templates {
            XCTAssertNoThrow(try template.validate(), "\(template.name) must pass material x finish validation")
        }
    }

    // MARK: Quality / confidence scoring (pure function)
    func testScoresAreClampedAndAnglePenalises() {
        let straight = OnDeviceFaceAnalyzer.combineScores(captureQuality: 0.9, detectionConfidence: 0.95,
                                                          yaw: 0, roll: 0, minPixelDimension: 1200)
        let turned = OnDeviceFaceAnalyzer.combineScores(captureQuality: 0.9, detectionConfidence: 0.95,
                                                        yaw: 0.55, roll: 0.2, minPixelDimension: 1200)
        XCTAssertGreaterThan(straight.confidence, turned.confidence)
        for v in [straight.quality, straight.confidence, turned.quality, turned.confidence] {
            XCTAssertTrue((0...1).contains(v))
        }
    }

    func testLowResolutionLowersQuality() {
        let hi = OnDeviceFaceAnalyzer.combineScores(captureQuality: 0, detectionConfidence: 0.9,
                                                    yaw: 0, roll: 0, minPixelDimension: 2000)
        let lo = OnDeviceFaceAnalyzer.combineScores(captureQuality: 0, detectionConfidence: 0.9,
                                                    yaw: 0, roll: 0, minPixelDimension: 200)
        XCTAssertGreaterThan(hi.quality, lo.quality)
    }

    // MARK: Renderer works with no photo / no metrics (spec requirement)
    func testSilhouetteRendererProducesImage() {
        let renderer = BezierTryOnRenderer()
        let design = EyewearSeedData.templates[0]
        let image = renderer.render(baseImage: nil, metrics: nil, design: design)
        XCTAssertEqual(image.size, renderer.canvasSize)
    }

    func testRendererWithMetricsProducesSizedImage() {
        let base = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 375)).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 375))
        }
        let metrics = FaceMetrics(leftPupil: CGPoint(x: 0.4, y: 0.42), rightPupil: CGPoint(x: 0.6, y: 0.42),
                                  faceAspectRatio: 1.25, jawTaperRatio: 0.8, pdRatio: 0.44, browToEyeRatio: 0.09)
        let image = BezierTryOnRenderer().render(baseImage: base, metrics: metrics,
                                                 design: EyewearSeedData.templates[2])
        XCTAssertEqual(image.size, base.size)
    }

    // MARK: Phase 2 ratio payload round-trips through FaceAnalysis
    func testPhase2RatiosRoundTripAndMetrics() {
        let ratios = FaceRatioDataPhase2(faceAspectRatio: 1.4, pdRatio: 0.45, browToEyeRatio: 0.08,
                                         jawTaperRatio: 0.7, yawRadians: 0.1, rollRadians: 0.02,
                                         captureQuality: 0.8, brightness: 0.5)
        let landmarks = FaceLandmarksData(leftEye: .init(x: 0.4, y: 0.45), rightEye: .init(x: 0.6, y: 0.45))
        let analysis = FaceAnalysis(photoSetId: UUID(), phase2Ratios: ratios, landmarks: landmarks, confidenceScore: 0.77)
        XCTAssertEqual(analysis.phase2Ratios?.faceAspectRatio, 1.4)
        XCTAssertEqual(analysis.phase2Ratios?.pdRatio, 0.45)
        XCTAssertEqual(analysis.metrics?.pdRatio, 0.45)
        XCTAssertEqual(analysis.metrics?.leftPupil.x, 0.4)
        // Phase 1 payload still decodes from the merged blob.
        XCTAssertNotNil(analysis.faceRatio)
    }
}
