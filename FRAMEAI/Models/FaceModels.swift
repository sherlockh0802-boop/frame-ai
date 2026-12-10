import Foundation
import SwiftData

@Model
final class FacePhotoSet {
    @Attribute(.unique) var id: UUID
    var angleType: String          // Phase 1: "front". Later: left45 / right45 / profile etc.
    var localImagePath: String     // Relative path inside the app sandbox. Never a cloud URL by default.
    var qualityScore: Double       // 0.0 - 1.0
    var isQualityPassed: Bool
    var capturedAt: Date

    init(id: UUID = UUID(), angleType: String = "front", localImagePath: String,
         qualityScore: Double = 0, isQualityPassed: Bool = false, capturedAt: Date = .now) {
        self.id = id; self.angleType = angleType; self.localImagePath = localImagePath
        self.qualityScore = qualityScore; self.isQualityPassed = isQualityPassed; self.capturedAt = capturedAt
    }
}

/// JSON payload stored in FaceAnalysis.faceRatioData
struct FaceRatioData: Codable {
    var faceWidthToHeight: Double?
    var foreheadRatio: Double?
    var cheekRatio: Double?
    var jawRatio: Double?
    var eyeSpacingRatio: Double?
}

/// JSON payload stored in FaceAnalysis.landmarksData
struct FaceLandmarksData: Codable {
    struct Point: Codable { var x: Double; var y: Double }
    var leftEye: Point?; var rightEye: Point?
    var leftEyebrow: [Point] = []; var rightEyebrow: [Point] = []
    var noseBridge: Point?; var noseTip: Point?
}

@Model
final class FaceAnalysis {
    @Attribute(.unique) var id: UUID
    var photoSetId: UUID
    var faceRatioData: Data
    var landmarksData: Data
    var confidenceScore: Double    // 0.0 - 1.0
    var analysisVersion: String

    init(id: UUID = UUID(), photoSetId: UUID,
         faceRatio: FaceRatioData = FaceRatioData(), landmarks: FaceLandmarksData = FaceLandmarksData(),
         confidenceScore: Double = 0, analysisVersion: String = "1.0") {
        self.id = id; self.photoSetId = photoSetId
        self.faceRatioData = (try? JSONEncoder().encode(faceRatio)) ?? Data()
        self.landmarksData = (try? JSONEncoder().encode(landmarks)) ?? Data()
        self.confidenceScore = min(max(confidenceScore, 0), 1)
        self.analysisVersion = analysisVersion
    }

    var faceRatio: FaceRatioData? { try? JSONDecoder().decode(FaceRatioData.self, from: faceRatioData) }
    var landmarks: FaceLandmarksData? { try? JSONDecoder().decode(FaceLandmarksData.self, from: landmarksData) }
}
