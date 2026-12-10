import UIKit

/// Phase 2 lightweight renderer: draws the frame as bezier lens shapes,
/// auto-fitted to pupil distance, eye height and head roll.
/// When there is no photo it draws on a sample face silhouette, so the
/// gallery works before any face setup (per the Phase 2 spec).
struct BezierTryOnRenderer: TryOnRenderingProtocol {
    var canvasSize = CGSize(width: 600, height: 750)  // used only for the silhouette

    func render(baseImage input: UIImage?, metrics: FaceMetrics?, design: EyewearDesign) -> UIImage {
        // Same memory rule as the SceneKit engine: previews render at most
        // 1200 px on the long edge (the stored photo is untouched).
        let baseImage = input.map { SceneKitTryOnEngine.downscaledForRender($0) }
        let size = baseImage?.size ?? canvasSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = baseImage?.scale ?? 2
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            if let baseImage {
                baseImage.draw(in: CGRect(origin: .zero, size: size))
            } else {
                drawSilhouette(in: cg, size: size)
            }
            drawGlasses(in: cg, size: size, metrics: metrics, design: design)
        }
    }

    // MARK: - Silhouette (no photo yet)

    private func drawSilhouette(in cg: CGContext, size: CGSize) {
        cg.setFillColor(UIColor.secondarySystemBackground.cgColor)
        cg.fill(CGRect(origin: .zero, size: size))
        let cx = size.width / 2
        let faceRect = CGRect(x: cx - size.width * 0.26, y: size.height * 0.16,
                              width: size.width * 0.52, height: size.height * 0.62)
        cg.setFillColor(UIColor.systemGray4.cgColor)
        cg.fillEllipse(in: faceRect)
        // Simplified eyes / nose / mouth so the fit reads as a face.
        cg.setFillColor(UIColor.systemGray2.cgColor)
        let eyeY = faceRect.minY + faceRect.height * 0.38
        for dx in [-faceRect.width * 0.20, faceRect.width * 0.20] {
            cg.fillEllipse(in: CGRect(x: cx + dx - 9, y: eyeY - 5, width: 18, height: 10))
        }
        cg.setStrokeColor(UIColor.systemGray2.cgColor)
        cg.setLineWidth(3)
        cg.strokeLineSegments(between: [CGPoint(x: cx, y: eyeY + 26), CGPoint(x: cx - 6, y: eyeY + 62)])
        let mouth = UIBezierPath()
        mouth.move(to: CGPoint(x: cx - 30, y: eyeY + 118))
        mouth.addQuadCurve(to: CGPoint(x: cx + 30, y: eyeY + 118), controlPoint: CGPoint(x: cx, y: eyeY + 130))
        mouth.stroke()
    }

    // MARK: - Glasses

    private func drawGlasses(in cg: CGContext, size: CGSize, metrics: FaceMetrics?, design: EyewearDesign) {
        // Fit: centre between pupils, front width = PD x 2.15 (same constant
        // the score calculator uses for its ideal width), rotated by roll.
        let pdPx: Double, centre: CGPoint, roll: Double
        if let metrics {
            pdPx = metrics.pdNormalized * size.width
            centre = CGPoint(x: (metrics.leftPupil.x + metrics.rightPupil.x) / 2 * size.width,
                             y: (metrics.leftPupil.y + metrics.rightPupil.y) / 2 * size.height)
            roll = metrics.rollAngle
        } else {
            pdPx = size.width * 0.30
            centre = CGPoint(x: size.width / 2, y: size.height * 0.40)
            roll = 0
        }
        let frontWidth = pdPx * 2.15 * (1 + design.frontPart.widthAdjustment / 133.0)
        let lensWidth = frontWidth * 0.44
        let lensHeight = lensWidth * lensHeightRatio(for: design.baseShapeValue)
        let bridgeWidth = frontWidth - lensWidth * 2
        let rimWidth = strokeWidth(for: design.rimThickness)
        let color = UIColor(hex: design.colorHex)

        cg.saveGState()
        cg.translateBy(x: centre.x, y: centre.y)
        cg.rotate(by: CGFloat(-roll))  // image space: y down, so roll sign flips

        let leftRect = CGRect(x: -frontWidth / 2, y: -lensHeight / 2, width: lensWidth, height: lensHeight)
        let rightRect = CGRect(x: frontWidth / 2 - lensWidth, y: -lensHeight / 2, width: lensWidth, height: lensHeight)

        // Lenses (tint / opacity / mirror hint)
        let lensFill = UIColor(hex: lensHex(design.lensColor))
            .withAlphaComponent(CGFloat(design.lensOpacity) * (design.lensMirror ? 0.55 : 0.35))
        for rect in [leftRect, rightRect] {
            let path = lensPath(shape: design.baseShapeValue, in: rect)
            lensFill.setFill(); path.fill()
        }

        // Rims
        color.setStroke()
        cg.setLineWidth(rimWidth)
        cg.setLineJoin(.round)
        if design.rimType == "rimless" {
            cg.setLineWidth(1.5)  // drill-mount: only a hairline lens edge
            for rect in [leftRect, rightRect] { lensPath(shape: design.baseShapeValue, in: rect).stroke() }
        } else if design.rimType == "halfRim" || design.rimType == "underRim" {
            for rect in [leftRect, rightRect] {
                partialRimPath(shape: design.baseShapeValue, in: rect, top: design.rimType == "halfRim").stroke()
            }
        } else {
            for rect in [leftRect, rightRect] { lensPath(shape: design.baseShapeValue, in: rect).stroke() }
            if design.baseShapeValue == .brow {
                // Browline: a heavier bar along the top of both lenses.
                cg.setLineWidth(rimWidth * 2.2)
                for rect in [leftRect, rightRect] {
                    partialRimPath(shape: design.baseShapeValue, in: rect, top: true).stroke()
                }
                cg.setLineWidth(rimWidth)
            }
        }

        // Bridge
        let bridge = UIBezierPath()
        bridge.move(to: CGPoint(x: -bridgeWidth / 2, y: -lensHeight * 0.18))
        bridge.addQuadCurve(to: CGPoint(x: bridgeWidth / 2, y: -lensHeight * 0.18),
                            controlPoint: CGPoint(x: 0, y: -lensHeight * 0.34))
        bridge.lineWidth = rimWidth
        bridge.stroke()

        // Temples: from each endpiece toward the image edge (ear direction in 2D).
        cg.setLineWidth(max(2, rimWidth * 0.8))
        for side in [-1.0, 1.0] {
            let temple = UIBezierPath()
            temple.move(to: CGPoint(x: side * frontWidth / 2, y: -lensHeight * 0.22))
            temple.addLine(to: CGPoint(x: side * (size.width / 2 + abs(centre.x - size.width / 2)), y: -lensHeight * 0.30))
            // The line above reaches the canvas edge from the rotated origin approximately;
            // exact ear position needs the Phase 3 3D model.
            temple.stroke()
        }
        cg.restoreGState()
    }

    // MARK: - Shape paths

    func lensPath(shape: BaseShape, in rect: CGRect) -> UIBezierPath {
        switch shape {
        case .round:
            return UIBezierPath(ovalIn: rect)
        case .oval:
            return UIBezierPath(ovalIn: rect.insetBy(dx: 0, dy: rect.height * 0.08))
        case .square:
            return UIBezierPath(roundedRect: rect, cornerRadius: rect.width * 0.08)
        case .wellington:
            // Slightly wider at the top, tapered at the bottom.
            let p = UIBezierPath()
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.08, y: rect.maxY))
            p.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.maxY),
                           controlPoint: CGPoint(x: rect.midX, y: rect.maxY + rect.height * 0.06))
            p.close()
            return p
        case .boston, .crownPanto:
            // Round with a flattened top.
            let p = UIBezierPath()
            p.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.12, y: rect.minY))
            p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY),
                           controlPoint: CGPoint(x: rect.maxX, y: rect.minY))
            p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.midY),
                           controlPoint: CGPoint(x: rect.maxX, y: rect.maxY + rect.height * 0.12))
            p.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.minY),
                           controlPoint: CGPoint(x: rect.minX, y: rect.minY))
            p.close()
            return p
        case .fox:
            // Cat-eye: outer corners lifted.
            // NOTE: both lenses use the same path here, so the cat-eye lift is
            // symmetric rather than outer-corner only. Mirroring per side is a
            // known Phase 2 simplification, to be fixed with the Phase 3 model.
            let p = UIBezierPath()
            p.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.10))
            p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY - rect.height * 0.04),
                           controlPoint: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.10))
            p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY),
                           controlPoint: CGPoint(x: rect.maxX, y: rect.maxY))
            p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.10),
                           controlPoint: CGPoint(x: rect.minX, y: rect.midY))
            p.close()
            return p
        case .brow:
            return UIBezierPath(roundedRect: rect, cornerRadius: rect.width * 0.18)
        }
    }

    private func partialRimPath(shape: BaseShape, in rect: CGRect, top: Bool) -> UIBezierPath {
        // Phase 2 approximation for half / under rim: a single arc along the
        // rim side only, instead of the full lens outline.
        _ = shape
        let arc = UIBezierPath()
        if top {
            arc.move(to: CGPoint(x: rect.minX, y: rect.midY))
            arc.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY),
                             controlPoint: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.28))
        } else {
            arc.move(to: CGPoint(x: rect.minX, y: rect.midY))
            arc.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY),
                             controlPoint: CGPoint(x: rect.midX, y: rect.maxY + rect.height * 0.28))
        }
        return arc
    }

    private func lensHeightRatio(for shape: BaseShape) -> Double {
        switch shape {
        case .round, .crownPanto: return 0.92
        case .square, .fox: return 0.72
        case .oval: return 0.68
        case .wellington, .boston, .brow: return 0.82
        }
    }

    private func strokeWidth(for rimThickness: String) -> CGFloat {
        switch rimThickness {
        case "thin": return 3
        case "thick": return 8
        case "extraThick": return 11
        default: return 5  // standard
        }
    }

    private func lensHex(_ lensColor: String) -> String {
        switch lensColor {
        case "smoke": return "#3A3F44"
        case "brown": return "#6B4A2B"
        case "green": return "#2E4B3F"
        case "blue": return "#2B4A6B"
        default: return "#BFD9E8"  // clear: faint blue-grey so the lens area is visible
        }
    }
}
