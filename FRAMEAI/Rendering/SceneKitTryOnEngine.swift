import SceneKit
import CoreImage
import UIKit

/// Phase 3 dedicated renderer (SceneKit + CoreImage).
/// - The 7 parts are built as independent SCNNodes from EyewearDesign parameters.
/// - The face photo itself is NEVER redrawn or regenerated: glasses are rendered
///   as a transparent layer and composited over the original pixels.
/// - Deterministic: fixed time (0), seeded procedural textures, no randomness
///   per render, so the same design + photo always yields the same image.
final class SceneKitTryOnEngine: TryOnRenderingProtocol {

    // MARK: Protocol entry point (photo optional)
    func render(baseImage: UIImage?, metrics: FaceMetrics?, design: EyewearDesign) -> UIImage {
        guard let baseImage, let metrics else {
            // Without a photo/metrics the 3D fit has no anchor; the Phase 2
            // 2D renderer (silhouette) remains the fallback.
            return BezierTryOnRenderer().render(baseImage: baseImage, metrics: metrics, design: design)
        }
        return render(baseImage: baseImage, metrics: metrics, design: design)
    }

    /// Longest edge used for rendering (memory rule for 4 GB devices):
    /// full-resolution photos are downscaled for the render pipeline, which
    /// bounds SceneKit snapshot + composite memory. The stored photo itself
    /// is untouched; only the preview pipeline works at this size.
    static let maxRenderDimension: CGFloat = 1200

    static func downscaledForRender(_ image: UIImage) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxRenderDimension else { return image }
        let scale = maxRenderDimension / longest
        let target = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    // MARK: Main render
    func render(baseImage input: UIImage, metrics: FaceMetrics, design: EyewearDesign) -> UIImage {
        // One render = one autoreleasepool scope, so the intermediate
        // SceneKit/CoreImage objects from batch renders (6 proposals,
        // comparisons) are released per item instead of accumulating.
        autoreleasepool {
            renderPooled(baseImage: Self.downscaledForRender(input), metrics: metrics, design: design)
        }
    }

    private func renderPooled(baseImage: UIImage, metrics: FaceMetrics, design: EyewearDesign) -> UIImage {
        let size = baseImage.size
        let scene = SCNScene()
        scene.background.contents = UIColor.clear

        // Orthographic camera, 1:1 with image pixels (y-up world).
        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = Double(size.height) / 2.0
        camera.zNear = 1
        camera.zFar = 2000
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(Float(size.width / 2), Float(size.height / 2), 800)
        scene.rootNode.addChildNode(cameraNode)

        // Studio lighting
        let key = SCNNode()
        key.light = SCNLight(); key.light?.type = .directional; key.light?.intensity = 1100
        key.eulerAngles = SCNVector3(-0.4, 0.3, 0)
        scene.rootNode.addChildNode(key)
        let fill = SCNNode()
        fill.light = SCNLight(); fill.light?.type = .ambient; fill.light?.intensity = 350
        scene.rootNode.addChildNode(fill)

        // Fit metrics in scene units (pixels)
        let pdPx = metrics.pdNormalized * size.width
        let frontWidth = pdPx * 2.15 * (1 + design.frontPart.widthAdjustment / 133.0)
        let fit = Fit(frontWidth: frontWidth,
                      lensWidth: frontWidth * 0.44,
                      lensHeight: frontWidth * 0.44 * lensHeightRatio(design.baseShapeValue)
                                  + design.frontPart.heightAdjustment * (frontWidth / 140.0),
                      bridgeWidth: frontWidth * 0.12 + (design.bridgePart.width - 18) * (frontWidth / 140.0),
                      pxPerMM: frontWidth / (133.0 + design.frontPart.widthAdjustment))

        let root = SCNNode()
        root.name = "eyewearRoot"
        root.position = anchor(for: metrics, in: size)
        root.eulerAngles = SCNVector3(Float(metrics.pitchAngle), Float(metrics.yawAngle), Float(-metrics.rollAngle))
        root.addChildNode(buildFrontNode(design: design, fit: fit))      // 1
        root.addChildNode(buildBridgeNode(design: design, fit: fit))     // 2
        root.addChildNode(buildTemplesNode(design: design, fit: fit))    // 3
        root.addChildNode(buildEndpieceNode(design: design, fit: fit))   // 4
        root.addChildNode(buildNosePadsNode(design: design, fit: fit))   // 5
        root.addChildNode(buildHingesNode(design: design, fit: fit))     // 6
        root.addChildNode(buildRimDetailNode(design: design, fit: fit))  // 7
        root.addChildNode(buildLensesNode(design: design, fit: fit))     // lenses
        scene.rootNode.addChildNode(root)

        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = scene
        renderer.pointOfView = cameraNode
        let layer = renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
        return compositeWithSkinShadow(baseImage: baseImage, glassesLayer: layer)
    }

    struct Fit {
        var frontWidth: Double
        var lensWidth: Double
        var lensHeight: Double
        var bridgeWidth: Double
        var pxPerMM: Double
    }

    private func anchor(for metrics: FaceMetrics, in size: CGSize) -> SCNVector3 {
        let midX = (metrics.leftPupil.x + metrics.rightPupil.x) / 2
        let midY = (metrics.leftPupil.y + metrics.rightPupil.y) / 2
        return SCNVector3(Float(midX * size.width), Float(size.height - midY * size.height), 0)
    }

    // MARK: - Shared geometry helpers

    /// Lens outline centred on the origin, in y-UP space.
    /// Paths are authored y-down (like the 2D renderer) and flipped.
    func lensOutline(shape: BaseShape, width: Double, height: Double) -> UIBezierPath {
        let rect = CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
        let path = BezierTryOnRenderer().lensPath(shape: shape, in: rect)
        var flip = CGAffineTransform(scaleX: 1, y: -1)
        let flipped = path.cgPath.copy(using: &flip) ?? path.cgPath
        return UIBezierPath(cgPath: flipped)
    }

    private func strokedShapeNode(path: UIBezierPath, width: Double, depth: Double, material: SCNMaterial, name: String) -> SCNNode {
        let stroked = path.cgPath.copy(strokingWithWidth: CGFloat(width), lineCap: .round, lineJoin: .round, miterLimit: 10)
        let geometry = SCNShape(path: UIBezierPath(cgPath: stroked), extrusionDepth: CGFloat(depth))
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.name = name
        return node
    }

    private func lensCentres(fit: Fit) -> [Double] {
        let offset = fit.bridgeWidth / 2 + fit.lensWidth / 2
        return [-offset, offset]
    }

    func rimWidthPx(for design: EyewearDesign, fit: Fit) -> Double {
        let base: Double
        switch design.rimThickness {
        case "thin": base = 2.2
        case "thick": base = 4.5
        case "extraThick": base = 6.5
        default: base = 3.2  // standard (mm)
        }
        return base * fit.pxPerMM
    }

    // MARK: - 1. Front
    private func buildFrontNode(design: EyewearDesign, fit: Fit) -> SCNNode {
        let node = SCNNode(); node.name = "front"
        let material = frameMaterial(for: design)
        let outline = lensOutline(shape: design.baseShapeValue, width: fit.lensWidth, height: fit.lensHeight)
        for centreX in lensCentres(fit: fit) {
            let translated = outline.copy() as! UIBezierPath
            translated.apply(CGAffineTransform(translationX: CGFloat(centreX), y: 0))
            switch design.rimType {
            case "rimless":
                break  // no rim geometry; lenses + mounts only (see lenses/endpieces)
            case "halfRim", "underRim":
                // Only the rim-side arc is built (y-up space: halfRim = top arc,
                // underRim = bottom arc), plus short side stubs down to the midline.
                let isTop = design.rimType == "halfRim"
                let arc = UIBezierPath()
                let midY = 0.0
                let edgeY = isTop ? fit.lensHeight / 2 : -fit.lensHeight / 2
                let leftX = centreX - fit.lensWidth / 2, rightX = centreX + fit.lensWidth / 2
                arc.move(to: CGPoint(x: leftX, y: midY))
                arc.addQuadCurve(to: CGPoint(x: rightX, y: midY),
                                 controlPoint: CGPoint(x: centreX, y: edgeY * 2 - midY))
                arc.move(to: CGPoint(x: leftX, y: midY))
                arc.addLine(to: CGPoint(x: leftX, y: edgeY * 0.55))
                arc.move(to: CGPoint(x: rightX, y: midY))
                arc.addLine(to: CGPoint(x: rightX, y: edgeY * 0.55))
                node.addChildNode(strokedShapeNode(path: arc, width: rimWidthPx(for: design, fit: fit),
                                                   depth: 3, material: material, name: "frontRimHalf"))
            default:  // fullRim
                node.addChildNode(strokedShapeNode(path: translated, width: rimWidthPx(for: design, fit: fit),
                                                   depth: 3.5, material: material, name: "frontRim"))
            }
        }
        if design.baseShapeValue == .brow {
            // Browline bar: a heavier stroke along the top of each lens.
            for centreX in lensCentres(fit: fit) {
                let bar = UIBezierPath()
                bar.move(to: CGPoint(x: centreX - fit.lensWidth / 2, y: fit.lensHeight / 2))
                bar.addLine(to: CGPoint(x: centreX + fit.lensWidth / 2, y: fit.lensHeight / 2))
                node.addChildNode(strokedShapeNode(path: bar, width: rimWidthPx(for: design, fit: fit) * 1.9,
                                                   depth: 4, material: material, name: "browBar"))
            }
        }
        node.eulerAngles.x = Float(design.frontPart.tiltAngle * .pi / 180)  // pantoscopic tilt
        return node
    }

    // MARK: - 2. Bridge
    private func buildBridgeNode(design: EyewearDesign, fit: Fit) -> SCNNode {
        let node = SCNNode(); node.name = "bridge"
        let material = frameMaterial(for: design)
        let yBase = fit.lensHeight * 0.16 + design.bridgePart.height * fit.pxPerMM
        let path = UIBezierPath()
        let lift: Double = design.bridgePart.shape == "keyhole" ? fit.lensHeight * 0.10
            : design.bridgePart.shape == "saddle" ? fit.lensHeight * 0.02 : fit.lensHeight * 0.06
        path.move(to: CGPoint(x: -fit.bridgeWidth / 2 - fit.lensWidth * 0.06, y: yBase))
        path.addQuadCurve(to: CGPoint(x: fit.bridgeWidth / 2 + fit.lensWidth * 0.06, y: yBase),
                          controlPoint: CGPoint(x: 0, y: yBase + lift))
        node.addChildNode(strokedShapeNode(path: path, width: rimWidthPx(for: design, fit: fit) * 0.9,
                                           depth: 3.5, material: material, name: "bridgeBar"))
        if design.bridgePart.shape == "keyhole" {
            // Keyhole notch: a small downward loop at the centre bottom.
            let notch = UIBezierPath(ovalIn: CGRect(x: -fit.bridgeWidth * 0.16, y: yBase - lift * 1.7,
                                                    width: fit.bridgeWidth * 0.32, height: lift * 1.5))
            node.addChildNode(strokedShapeNode(path: notch, width: rimWidthPx(for: design, fit: fit) * 0.7,
                                               depth: 3, material: material, name: "bridgeKeyhole"))
        }
        return node
    }

    // MARK: - 3. Temples
    private func buildTemplesNode(design: EyewearDesign, fit: Fit) -> SCNNode {
        let node = SCNNode(); node.name = "temples"
        let material = frameMaterial(for: design)
        let thicknessMM: Double = design.templePart.thickness == "thin" ? 3 : design.templePart.thickness == "thick" ? 6 : 4.5
        let heightMM: Double = design.templePart.design == "wide" ? 9 : design.templePart.design == "slim" ? 4.5 : 6.5
        let lengthPx = design.templePart.length * fit.pxPerMM
        for side in [-1.0, 1.0] {
            let box = SCNBox(width: CGFloat(thicknessMM * fit.pxPerMM),
                             height: CGFloat(heightMM * fit.pxPerMM),
                             length: CGFloat(lengthPx), chamferRadius: CGFloat(fit.pxPerMM))
            box.materials = [material]
            let temple = SCNNode(geometry: box)
            temple.name = "temple"
            temple.position = SCNVector3(Float(side * fit.frontWidth / 2), Float(fit.lensHeight * 0.30),
                                         Float(-lengthPx / 2))
            temple.eulerAngles.y = Float(side * -0.04)  // slight inward wrap
            temple.eulerAngles.z = Float(side * Double(design.frontPart.tiltAngle) * .pi / 180 * 0.2)
            node.addChildNode(temple)
        }
        return node
    }

    // MARK: - 4. Endpieces
    private func buildEndpieceNode(design: EyewearDesign, fit: Fit) -> SCNNode {
        let node = SCNNode(); node.name = "endpiece"
        let material = frameMaterial(for: design)
        let volume = (4.0 + max(0, design.endpiecePart.width)) * fit.pxPerMM
        for side in [-1.0, 1.0] {
            let box = SCNBox(width: CGFloat(volume), height: CGFloat(volume * 1.15),
                             length: CGFloat(3.5 * fit.pxPerMM), chamferRadius: CGFloat(fit.pxPerMM * 0.8))
            box.materials = [material]
            let piece = SCNNode(geometry: box)
            piece.name = "endpieceBlock"
            piece.position = SCNVector3(Float(side * (fit.frontWidth / 2 - volume / 2)),
                                        Float(fit.lensHeight * 0.30), 0)
            if design.endpiecePart.design == "angular" { piece.eulerAngles.z = Float(side * 0.18) }
            node.addChildNode(piece)
            if design.endpiecePart.decoration != "none" {
                // Rivet / logo dot on the front face of the endpiece.
                let rivet = SCNSphere(radius: CGFloat(1.4 * fit.pxPerMM))
                let metal = SCNMaterial()
                metal.lightingModel = .physicallyBased
                metal.diffuse.contents = UIColor(hex: design.hingePart.colorHex)
                metal.metalness.contents = 0.95; metal.roughness.contents = 0.25
                rivet.materials = [metal]
                let dot = SCNNode(geometry: rivet)
                dot.name = "endpieceDecoration"
                dot.position = SCNVector3(piece.position.x, piece.position.y, Float(2.2 * fit.pxPerMM))
                node.addChildNode(dot)
            }
        }
        return node
    }

    // MARK: - 5. Nose pads
    private func buildNosePadsNode(design: EyewearDesign, fit: Fit) -> SCNNode {
        let node = SCNNode(); node.name = "nosePads"
        let part = design.nosePadPart
        let radiusMM: Double = part.size == "small" ? 3.2 : part.size == "large" ? 5.0 : 4.2
        for side in [-1.0, 1.0] {
            let sphere = SCNSphere(radius: CGFloat(radiusMM * fit.pxPerMM))
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            if part.type == "integrated" {
                material.diffuse.contents = UIColor(hex: design.colorHex)
                material.roughness.contents = 0.5
            } else {
                material.diffuse.contents = UIColor(hex: part.colorHex == "#00000000" ? "#E8E4DA" : part.colorHex)
                material.roughness.contents = part.type == "silicone" ? 0.85 : 0.35
                if part.type == "metal" { material.metalness.contents = 0.9 }
            }
            sphere.materials = [material]
            let pad = SCNNode(geometry: sphere)
            pad.name = "nosePad"
            pad.scale = SCNVector3(0.62, 1.0, 0.30)
            pad.position = SCNVector3(Float(side * fit.bridgeWidth * 0.42),
                                      Float(-fit.lensHeight * 0.06), Float(-1.6 * fit.pxPerMM))
            node.addChildNode(pad)
            if part.type != "integrated" {
                // Pad arm (クリングス): thin cylinder from bridge to pad.
                let arm = SCNCylinder(radius: CGFloat(0.55 * fit.pxPerMM), height: CGFloat(4.5 * fit.pxPerMM))
                let armMaterial = SCNMaterial()
                armMaterial.diffuse.contents = UIColor.lightGray
                armMaterial.metalness.contents = 0.9; armMaterial.roughness.contents = 0.3
                arm.materials = [armMaterial]
                let armNode = SCNNode(geometry: arm)
                armNode.name = "padArm"
                armNode.eulerAngles.z = Float(side * 0.7)
                armNode.position = SCNVector3(Float(side * fit.bridgeWidth * 0.30),
                                              Float(fit.lensHeight * 0.02), Float(-1.2 * fit.pxPerMM))
                node.addChildNode(armNode)
            }
        }
        return node
    }

    // MARK: - 6. Hinges
    private func buildHingesNode(design: EyewearDesign, fit: Fit) -> SCNNode {
        let node = SCNNode(); node.name = "hinges"
        for side in [-1.0, 1.0] {
            let barrels = design.hingePart.specification == "barrel7" ? 7
                : design.hingePart.specification == "barrel5" ? 5 : 3
            let cylinder = SCNCylinder(radius: CGFloat(1.7 * fit.pxPerMM),
                                       height: CGFloat(Double(barrels) * 1.15 * fit.pxPerMM))
            let material = SCNMaterial()
            material.lightingModel = .physicallyBased
            if design.hingePart.isExposed {
                material.diffuse.contents = UIColor(hex: design.hingePart.colorHex)
                material.metalness.contents = 0.95; material.roughness.contents = 0.22
            } else {
                material.diffuse.contents = UIColor(hex: design.colorHex)
                material.metalness.contents = 0.2; material.roughness.contents = 0.5
            }
            cylinder.materials = [material]
            let hinge = SCNNode(geometry: cylinder)
            hinge.name = "hinge"
            hinge.position = SCNVector3(Float(side * fit.frontWidth / 2), Float(fit.lensHeight * 0.30),
                                        Float(-1.2 * fit.pxPerMM))
            node.addChildNode(hinge)
        }
        return node
    }

    // MARK: - 7. Rim detail
    private func buildRimDetailNode(design: EyewearDesign, fit: Fit) -> SCNNode {
        let node = SCNNode(); node.name = "rimDetail"
        let part = design.rimDetailPart
        guard part.edging != "none" || part.detail == "grooved" else { return node }
        let innerMaterial = SCNMaterial()
        innerMaterial.lightingModel = .physicallyBased
        if part.edging == "metalLine" {
            innerMaterial.diffuse.contents = UIColor(hex: part.grooveColorHex ?? "#C9A227")
            innerMaterial.metalness.contents = 0.95; innerMaterial.roughness.contents = 0.25
        } else {
            innerMaterial.diffuse.contents = UIColor(hex: part.grooveColorHex ?? design.colorHex)
            innerMaterial.roughness.contents = 0.4
        }
        for centreX in lensCentres(fit: fit) {
            let inner = lensOutline(shape: design.baseShapeValue, width: fit.lensWidth * 0.90, height: fit.lensHeight * 0.88)
            inner.apply(CGAffineTransform(translationX: CGFloat(centreX), y: 0))
            node.addChildNode(strokedShapeNode(path: inner, width: 1.3 * fit.pxPerMM, depth: 3.6,
                                               material: innerMaterial, name: "innerRim"))
            if part.detail == "grooved" {
                // Milled-dot accent along the top edge of the lens.
                for i in 0..<7 {
                    let t = Double(i) / 6.0
                    let dot = SCNSphere(radius: CGFloat(0.8 * fit.pxPerMM))
                    dot.materials = [innerMaterial]
                    let dotNode = SCNNode(geometry: dot)
                    dotNode.name = "milledDot"
                    let x = centreX + (t - 0.5) * fit.lensWidth * 0.8
                    let y = fit.lensHeight / 2 + rimWidthPx(for: design, fit: fit) * 0.4
                    dotNode.position = SCNVector3(Float(x), Float(y), Float(1.8 * fit.pxPerMM))
                    node.addChildNode(dotNode)
                }
            }
        }
        return node
    }

    // MARK: - Lenses
    private func buildLensesNode(design: EyewearDesign, fit: Fit) -> SCNNode {
        let node = SCNNode(); node.name = "lenses"
        let material = lensMaterial(for: design)
        for centreX in lensCentres(fit: fit) {
            let outline = lensOutline(shape: design.baseShapeValue, width: fit.lensWidth * 0.97, height: fit.lensHeight * 0.97)
            outline.apply(CGAffineTransform(translationX: CGFloat(centreX), y: 0))
            let geometry = SCNShape(path: outline, extrusionDepth: 1.2)
            geometry.materials = [material]
            let lens = SCNNode(geometry: geometry)
            lens.name = "lens"
            node.addChildNode(lens)
        }
        return node
    }

    // MARK: - Materials

    func frameMaterial(for design: EyewearDesign) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        if let texture = ProceduralTextureGenerator.texture(for: design) {
            material.diffuse.contents = texture
        } else {
            material.diffuse.contents = UIColor(hex: design.colorHex)
        }
        let (metalness, roughness) = Self.metalnessRoughness(material: design.materialValue, finish: design.finishValue)
        material.metalness.contents = metalness
        material.roughness.contents = roughness
        let alpha = UIColor(hex: design.colorHex).cgColor.alpha
        if alpha < 0.99 { material.transparency = alpha }
        return material
    }

    static func metalnessRoughness(material: EyewearMaterial, finish: EyewearFinish) -> (metalness: Double, roughness: Double) {
        let finishRoughness: Double
        switch finish {
        case .gloss, .polish: finishRoughness = 0.12
        case .satin: finishRoughness = 0.35
        case .matte: finishRoughness = 0.62
        case .hairline: finishRoughness = 0.42
        case .antique: finishRoughness = 0.5
        }
        switch material {
        case .titanium, .betaTitanium, .stainless:
            return (0.92, finishRoughness)
        case .combination:
            return (0.55, finishRoughness)
        case .wood:
            return (0.0, max(finishRoughness, 0.7))
        case .acetate, .tr90:
            return (0.0, finishRoughness)
        }
    }

    private func lensMaterial(for design: EyewearDesign) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = Self.lensUIColor(design.lensColor)
        // Opacity 0 = fully clear. Even a "clear" lens keeps a faint presence.
        material.transparency = 1.0 - (0.12 + design.lensOpacity * 0.78)
        if design.lensMirror {
            material.reflective.contents = UIColor(white: 0.92, alpha: 1)
            material.metalness.contents = 0.85
            material.roughness.contents = 0.06
        } else {
            material.roughness.contents = 0.05
        }
        if design.lensGradient {
            material.diffuse.contents = Self.gradientLensTexture(color: design.lensColor, opacity: design.lensOpacity)
            material.transparency = 1.0
        }
        return material
    }

    static func lensUIColor(_ lensColor: String) -> UIColor {
        switch lensColor {
        case "gray", "smoke": return UIColor(hex: "#3A3F44")
        case "brown": return UIColor(hex: "#6B4A2B")
        case "green": return UIColor(hex: "#2E4B3F")
        case "blue": return UIColor(hex: "#2B4A6B")
        case "pink": return UIColor(hex: "#D98CA6")
        case "yellow": return UIColor(hex: "#E3C565")
        default: return UIColor(hex: "#BFD9E8")  // clear
        }
    }

    static func gradientLensTexture(color: String, opacity: Double) -> UIImage {
        let size = CGSize(width: 64, height: 64)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let base = lensUIColor(color)
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: [base.withAlphaComponent(0.15 + opacity * 0.8).cgColor,
                                               base.withAlphaComponent(0.03).cgColor] as CFArray,
                                      locations: [0, 1])!
            ctx.cgContext.drawLinearGradient(gradient, start: .zero,
                                             end: CGPoint(x: 0, y: size.height), options: [])
        }
    }

    private func lensHeightRatio(_ shape: BaseShape) -> Double {
        switch shape {
        case .round, .crownPanto: return 0.92
        case .square, .fox: return 0.72
        case .oval: return 0.68
        case .wellington, .boston, .brow: return 0.82
        }
    }

    // MARK: - Shadow composite (CoreImage) — the photo's pixels are only ever
    // darkened slightly where the glasses cast a shadow; never redrawn.
    private func compositeWithSkinShadow(baseImage: UIImage, glassesLayer: UIImage) -> UIImage {
        guard let baseCI = CIImage(image: baseImage), let glassesCI = CIImage(image: glassesLayer) else { return baseImage }
        let extent = baseCI.extent
        let shadow = glassesCI
            .transformed(by: CGAffineTransform(translationX: 0, y: -6))
            .applyingGaussianBlur(sigma: 8)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.28)])
            .cropped(to: extent)
        let final = glassesCI.cropped(to: extent).composited(over: shadow.composited(over: baseCI))
        let context = CIContext()
        guard let cg = context.createCGImage(final, from: extent) else { return baseImage }
        return UIImage(cgImage: cg, scale: baseImage.scale, orientation: baseImage.imageOrientation)
    }
}
