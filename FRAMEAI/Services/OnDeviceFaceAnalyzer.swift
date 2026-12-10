import Foundation
import Vision
import UIKit
import CoreImage

enum FaceAnalysisError: LocalizedError {
    case noFaceDetected
    case imageConversionFailed
    var errorDescription: String? {
        switch self {
        case .noFaceDetected: return "顔が検出できませんでした。正面を向いた明るい写真で再試行してください。"
        case .imageConversionFailed: return "画像を解析用に変換できませんでした。"
        }
    }
}

struct FaceAnalysisOutput {
    var metrics: FaceMetrics
    var ratios: FaceRatioDataPhase2
    var landmarks: FaceLandmarksData
    var qualityScore: Double      // 0.0-1.0, stored on FacePhotoSet
    var confidenceScore: Double   // 0.0-1.0, stored on FaceAnalysis
    var isQualityPassed: Bool
    var warnings: [String]
}

/// On-device face analysis with Vision. Nothing leaves the device:
/// no network code exists in this type, by design.
enum OnDeviceFaceAnalyzer {
    static let analysisVersion = "2.0"
    static let qualityPassThreshold = 0.6

    static func analyze(image: UIImage) async throws -> FaceAnalysisOutput {
        guard let cgImage = image.cgImage ?? image.ciImage.flatMap({ ci in
            CIContext().createCGImage(ci, from: ci.extent)
        }) else { throw FaceAnalysisError.imageConversionFailed }

        let orientation = CGImagePropertyOrientation(image.imageOrientation)

        // 1) Landmarks
        let landmarksRequest = VNDetectFaceLandmarksRequest()
        try VNImageRequestHandler(cgImage: cgImage, orientation: orientation).perform([landmarksRequest])
        guard let faces = landmarksRequest.results, !faces.isEmpty else { throw FaceAnalysisError.noFaceDetected }
        // If several faces are in frame, analyse the largest (documented behaviour).
        let face = faces.max(by: { area($0.boundingBox) < area($1.boundingBox) })!

        // 2) Capture quality (separate perform: the two requests return separate observations)
        var captureQuality: Double = 0
        let qualityRequest = VNDetectFaceCaptureQualityRequest()
        if (try? VNImageRequestHandler(cgImage: cgImage, orientation: orientation).perform([qualityRequest])) != nil,
           let match = qualityRequest.results?.min(by: {
               abs($0.boundingBox.minX - face.boundingBox.minX) + abs($0.boundingBox.minY - face.boundingBox.minY)
               < abs($1.boundingBox.minX - face.boundingBox.minX) + abs($1.boundingBox.minY - face.boundingBox.minY)
           }), let q = match.faceCaptureQuality {
            captureQuality = Double(q)
        }

        return buildOutput(face: face, captureQuality: captureQuality,
                           pixelWidth: Double(cgImage.width), pixelHeight: Double(cgImage.height),
                           brightness: meanBrightness(cgImage: cgImage))
    }

    // MARK: - Pure scoring (unit-tested, no Vision dependency)

    /// quality: capture quality + resolution, penalised by head angle.
    /// confidence: detection confidence + capture quality, penalised more
    /// strongly by angle, because ratios from a turned face are unreliable.
    static func combineScores(captureQuality: Double, detectionConfidence: Double,
                              yaw: Double, roll: Double, minPixelDimension: Double)
        -> (quality: Double, confidence: Double) {
        let resolutionFactor = min(1.0, max(0.0, minPixelDimension / 600.0))
        let anglePenalty = min(0.5, (abs(yaw) / 0.6 + abs(roll) / 0.6) * 0.25)
        let qualityBase = captureQuality > 0 ? captureQuality : 0.55 * resolutionFactor + 0.25
        let quality = clamp01(qualityBase * (0.6 + 0.4 * resolutionFactor) - anglePenalty * 0.5)
        let confidence = clamp01((0.5 * detectionConfidence + 0.5 * (captureQuality > 0 ? captureQuality : qualityBase)) - anglePenalty)
        return (quality, confidence)
    }

    static func clamp01(_ v: Double) -> Double { min(1, max(0, v)) }
    private static func area(_ r: CGRect) -> Double { Double(r.width * r.height) }

    // MARK: - Output construction

    private static func buildOutput(face: VNFaceObservation, captureQuality: Double,
                                    pixelWidth: Double, pixelHeight: Double, brightness: Double) -> FaceAnalysisOutput {
        let bbox = face.boundingBox  // Vision space: normalized, origin bottom-left
        // Pixel-space dimensions (normalized coords must be scaled per axis,
        // otherwise ratios are distorted by the image aspect ratio).
        let faceWidthPx = Double(bbox.width) * pixelWidth
        let faceHeightPx = Double(bbox.height) * pixelHeight

        // Convert a landmark region (points normalized within the face bbox)
        // to top-left-origin image coordinates used across the app.
        func absolutePoints(_ region: VNFaceLandmarkRegion2D?) -> [CGPoint] {
            guard let region else { return [] }
            return region.normalizedPoints.map { p in
                let vx = Double(bbox.minX) + Double(p.x) * Double(bbox.width)
                let vy = Double(bbox.minY) + Double(p.y) * Double(bbox.height)
                return CGPoint(x: vx, y: 1.0 - vy)
            }
        }
        func centre(_ points: [CGPoint]) -> CGPoint? {
            guard !points.isEmpty else { return nil }
            return CGPoint(x: points.map(\.x).reduce(0, +) / Double(points.count),
                           y: points.map(\.y).reduce(0, +) / Double(points.count))
        }
        func point(_ p: CGPoint?) -> FaceLandmarksData.Point? { p.map { .init(x: Double($0.x), y: Double($0.y)) } }

        let landmarks = face.landmarks
        // Pupils when Vision provides them, otherwise eye centres.
        let leftPupil = centre(absolutePoints(landmarks?.leftPupil)) ?? centre(absolutePoints(landmarks?.leftEye))
        let rightPupil = centre(absolutePoints(landmarks?.rightPupil)) ?? centre(absolutePoints(landmarks?.rightEye))
        let leftBrow = absolutePoints(landmarks?.leftEyebrow)
        let rightBrow = absolutePoints(landmarks?.rightEyebrow)
        let nosePoints = absolutePoints(landmarks?.nose)
        let noseBridge = nosePoints.min(by: { $0.y < $1.y })   // topmost nose point (top-left space)
        let noseTip = centre(nosePoints)

        let storedLandmarks = FaceLandmarksData(
            leftEye: point(leftPupil), rightEye: point(rightPupil),
            leftEyebrow: leftBrow.map { .init(x: Double($0.x), y: Double($0.y)) },
            rightEyebrow: rightBrow.map { .init(x: Double($0.x), y: Double($0.y)) },
            noseBridge: point(noseBridge), noseTip: point(noseTip))

        // Relative ratios only — absolute mm is never asserted (photo scale is unknown).
        let pdPx = (leftPupil != nil && rightPupil != nil)
            ? hypot(Double(rightPupil!.x - leftPupil!.x) * pixelWidth, Double(rightPupil!.y - leftPupil!.y) * pixelHeight) : 0
        let pdRatio = faceWidthPx > 0 ? pdPx / faceWidthPx : 0

        let browCentreY = centre(leftBrow + rightBrow).map { Double($0.y) * pixelHeight } ?? 0
        let eyeCentreY = (leftPupil != nil && rightPupil != nil)
            ? (Double(leftPupil!.y + rightPupil!.y) / 2) * pixelHeight : 0
        let browToEyeRatio = faceHeightPx > 0 ? abs(eyeCentreY - browCentreY) / faceHeightPx : 0

        let jawTaper = jawTaperRatio(contour: absolutePoints(landmarks?.faceContour), bbox: bbox)

        let yaw = face.yaw?.doubleValue ?? 0
        let roll = face.roll?.doubleValue ?? 0
        let ratios = FaceRatioDataPhase2(
            faceAspectRatio: faceWidthPx > 0 ? faceHeightPx / faceWidthPx : 0,
            pdRatio: pdRatio, browToEyeRatio: browToEyeRatio, jawTaperRatio: jawTaper,
            yawRadians: yaw, rollRadians: roll, captureQuality: captureQuality, brightness: brightness)

        let scores = combineScores(captureQuality: captureQuality,
                                   detectionConfidence: Double(face.confidence),
                                   yaw: yaw, roll: roll,
                                   minPixelDimension: min(pixelWidth, pixelHeight))
        var warnings: [String] = []
        if abs(yaw) > 0.3 { warnings.append("顔が横を向いています（Yaw \(Int(abs(yaw) * 57.3))°）。正面の写真がおすすめです。") }
        if abs(roll) > 0.3 { warnings.append("顔が傾いています（Roll \(Int(abs(roll) * 57.3))°）。") }
        if brightness < 0.25 { warnings.append("写真が暗めです。明るい場所だと検出精度が上がります。") }
        if captureQuality == 0 { warnings.append("画質スコアが取得できなかったため、信頼度は推定値です。") }

        let metrics = FaceMetrics(
            leftPupil: leftPupil ?? CGPoint(x: 0.4, y: 0.45), rightPupil: rightPupil ?? CGPoint(x: 0.6, y: 0.45),
            pitchAngle: face.pitch?.doubleValue ?? 0, yawAngle: yaw, rollAngle: roll,
            faceAspectRatio: ratios.faceAspectRatio, jawTaperRatio: jawTaper,
            pdRatio: pdRatio, browToEyeRatio: browToEyeRatio)

        return FaceAnalysisOutput(metrics: metrics, ratios: ratios, landmarks: storedLandmarks,
                                  qualityScore: scores.quality, confidenceScore: scores.confidence,
                                  isQualityPassed: scores.quality >= qualityPassThreshold && abs(yaw) <= 0.45,
                                  warnings: warnings)
    }

    /// Jaw width (lower-face contour) / cheek width (widest contour).
    /// Falls back to a neutral 0.78 when the contour is unavailable.
    private static func jawTaperRatio(contour: [CGPoint], bbox: CGRect) -> Double {
        guard contour.count >= 6 else { return 0.78 }
        let minY = contour.map(\.y).min()!, maxY = contour.map(\.y).max()!
        let height = maxY - minY
        guard height > 0 else { return 0.78 }
        func width(inBand lo: Double, _ hi: Double) -> Double {
            let pts = contour.filter { (($0.y - minY) / height) >= lo && (($0.y - minY) / height) <= hi }
            guard let a = pts.map(\.x).min(), let b = pts.map(\.x).max() else { return 0 }
            return b - a
        }
        // Top-left space: larger y = lower on the face.
        let cheek = width(inBand: 0.25, 0.5)
        let jaw = width(inBand: 0.68, 0.88)
        guard cheek > 0, jaw > 0 else { return 0.78 }
        return min(1.0, max(0.4, jaw / cheek))
    }

    private static func meanBrightness(cgImage: CGImage) -> Double {
        let ci = CIImage(cgImage: cgImage)
        let average = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)])
        guard let output = average?.outputImage else { return 0.5 }
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext().render(output, toBitmap: &pixel, rowBytes: 4,
                           bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        return (0.2126 * Double(pixel[0]) + 0.7152 * Double(pixel[1]) + 0.0722 * Double(pixel[2])) / 255.0
    }
}

extension CGImagePropertyOrientation {
    init(_ uiOrientation: UIImage.Orientation) {
        switch uiOrientation {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
