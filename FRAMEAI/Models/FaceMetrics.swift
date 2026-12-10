import Foundation

/// Face measurements consumed by TryOnRenderEngine (Phase 3) and
/// DiagnosisScoreCalculator (Phase 2). Produced by the Phase 2 face analysis
/// and persisted via FaceAnalysis.faceRatioData / landmarksData.
///
/// Coordinate contract (important):
/// - `leftPupil` / `rightPupil` are NORMALIZED (0.0-1.0) image coordinates
///   with the origin at the TOP-LEFT and y growing DOWNWARD (UIKit/UIImage space).
///   If the source is Vision (origin bottom-left), flip y (`1 - y`) before storing.
/// - Angles are in RADIANS.
struct FaceMetrics: Codable, Equatable {
    var leftPupil: CGPoint
    var rightPupil: CGPoint

    var pitchAngle: Double = 0   // rotation around X (nodding)
    var yawAngle: Double = 0     // rotation around Y (turning left/right)
    var rollAngle: Double = 0    // rotation around Z (tilting head)

    var faceAspectRatio: Double  // face height / face width. Long face ≈ > 1.35
    var jawTaperRatio: Double    // jaw width / cheek width. Round/base ≈ > 0.82
    var pdRatio: Double          // pupil distance / face width (≈ 0.42-0.46 typical)
    var browToEyeRatio: Double   // brow-to-eye distance / face height

    /// Pupil distance in normalized units.
    var pdNormalized: Double { hypot(rightPupil.x - leftPupil.x, rightPupil.y - leftPupil.y) }
}
