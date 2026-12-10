import Foundation

// Phase 2 additions. FaceRatioData stays a Codable JSON payload, so these
// fields extend the Phase 1 struct WITHOUT a SwiftData schema migration.
// (FaceRatioData itself is declared in FaceModels.swift; this file adds the
// Phase 2 payload via a separate struct stored in the same JSON blob.)
//
// NOTE: FaceRatioData in FaceModels.swift is extended by encoding the Phase 2
// values into the same Data using FaceRatioDataPhase2 below, merged at write
// time by OnDeviceFaceAnalyzer. See FaceAnalysis.metrics / .phase2Ratios.

/// Phase 2 ratio payload (all RELATIVE values — never absolute mm).
struct FaceRatioDataPhase2: Codable, Equatable {
    var faceAspectRatio: Double = 0   // face height / face width (face width = 1.0)
    var pdRatio: Double = 0           // pupil distance / face width
    var browToEyeRatio: Double = 0    // brow-eye distance / face height
    var jawTaperRatio: Double = 0     // jaw width / cheek width (contour sharpness)
    var yawRadians: Double = 0
    var rollRadians: Double = 0
    var captureQuality: Double = 0    // Vision faceCaptureQuality, 0.0-1.0 (0 if unavailable)
    var brightness: Double = 0        // mean luminance, 0.0-1.0
}

extension FaceLandmarksData {
    /// Every stored landmark as (name, point) in normalized TOP-LEFT image space, for overlay drawing.
    var overlayPoints: [(name: String, point: Point)] {
        var result: [(String, Point)] = []
        if let leftEye { result.append(("leftEye", leftEye)) }
        if let rightEye { result.append(("rightEye", rightEye)) }
        result += leftEyebrow.map { ("leftEyebrow", $0) }
        result += rightEyebrow.map { ("rightEyebrow", $0) }
        if let noseBridge { result.append(("noseBridge", noseBridge)) }
        if let noseTip { result.append(("noseTip", noseTip)) }
        return result
    }
}

extension FaceAnalysis {
    /// Phase 2 factory: stores the Phase 1 and Phase 2 ratio payloads merged
    /// into the single faceRatioData blob (each decoder ignores the other's keys).
    convenience init(photoSetId: UUID, phase2Ratios: FaceRatioDataPhase2,
                     landmarks: FaceLandmarksData, confidenceScore: Double,
                     analysisVersion: String = "2.0") {
        self.init(photoSetId: photoSetId, faceRatio: FaceRatioData(), landmarks: landmarks,
                  confidenceScore: confidenceScore, analysisVersion: analysisVersion)
        if let merged = Self.mergedRatioData(phase2: phase2Ratios) { faceRatioData = merged }
    }

    static func mergedRatioData(phase2: FaceRatioDataPhase2) -> Data? {
        guard let data = try? JSONEncoder().encode(phase2),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var base: [String: Any] = [:]
        // Keep the Phase 1 summary field populated for any Phase 1 reader.
        if phase2.faceAspectRatio > 0 { base["faceWidthToHeight"] = 1.0 / phase2.faceAspectRatio }
        for (k, v) in dict { base[k] = v }
        return try? JSONSerialization.data(withJSONObject: base)
    }

    /// The Phase 2 ratios, decoded from the same JSON Data as faceRatioData.
    /// The analyzer writes both payloads merged into one JSON object; unknown
    /// keys are ignored by each decoder, so the two structs can share the blob.
    var phase2Ratios: FaceRatioDataPhase2? {
        try? JSONDecoder().decode(FaceRatioDataPhase2.self, from: faceRatioData)
    }

    /// FaceMetrics for DiagnosisScoreCalculator / TryOnRenderEngine, if the
    /// stored landmarks contain both pupils (stored as eye centres by the analyzer).
    var metrics: FaceMetrics? {
        guard let ratios = phase2Ratios, let landmarks,
              let left = landmarks.leftEye, let right = landmarks.rightEye else { return nil }
        return FaceMetrics(
            leftPupil: CGPoint(x: left.x, y: left.y),
            rightPupil: CGPoint(x: right.x, y: right.y),
            pitchAngle: 0,
            yawAngle: ratios.yawRadians,
            rollAngle: ratios.rollRadians,
            faceAspectRatio: ratios.faceAspectRatio,
            jawTaperRatio: ratios.jawTaperRatio,
            pdRatio: ratios.pdRatio,
            browToEyeRatio: ratios.browToEyeRatio)
    }
}
