import SceneKit
import CoreImage
import UIKit

final class TryOnRenderEngine {

    /// Builds the eyewear as 7 independent SCNNodes and composites it over the base photo.
    ///
    /// STATUS (Phase 1 integration): the pipeline (camera / lighting / anchoring /
    /// shadow composite) is implemented, but every build*Node below is still a
    /// Phase 3 stub returning an empty, NAMED node. Until the geometry is built,
    /// render() returns the base image with no visible glasses. The named nodes
    /// keep the 7-part structure verifiable in tests.
    func render(baseImage: UIImage, metrics: FaceMetrics, design: EyewearDesign) -> UIImage {
        let size = baseImage.size
        let scene = SCNScene()
        // FIXED: without a clear background the snapshot is an opaque black
        // rectangle and the composite would hide the face.
        scene.background.contents = UIColor.clear

        // 1. Orthographic camera matched 1:1 to image pixel coordinates.
        //    SceneKit's y axis points UP, image space points DOWN, so the
        //    conversion happens in anchor(for:in:) below.
        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = Double(size.height) / 2.0
        camera.zNear = 1
        camera.zFar = 1000
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(Float(size.width / 2), Float(size.height / 2), 500)
        scene.rootNode.addChildNode(cameraNode)

        // 2. Studio lighting for frame gloss and lens reflection
        let lightNode = SCNNode()
        lightNode.light = SCNLight()
        lightNode.light?.type = .directional
        lightNode.light?.intensity = 1200
        lightNode.eulerAngles = SCNVector3(-0.4, 0.3, 0)
        scene.rootNode.addChildNode(lightNode)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 300
        scene.rootNode.addChildNode(ambient)

        // 3. Eyewear root, anchored between the pupils
        let eyewearRoot = SCNNode()
        eyewearRoot.name = "eyewearRoot"
        eyewearRoot.position = anchor(for: metrics, in: size)
        // FIXED: the original draft fed yawAngle into the X (pitch) slot as yaw*0.3.
        // Pitch / yaw / roll now map to X / Y / Z respectively.
        eyewearRoot.eulerAngles = SCNVector3(
            Float(metrics.pitchAngle), Float(metrics.yawAngle), Float(-metrics.rollAngle))
        // NOTE (Phase 3 TODO): no scale is applied yet. The front geometry is
        // expected to be built at a nominal width and then scaled by
        // (metrics.pdNormalized * size.width) / nominalPDInSceneUnits.

        // 4. Seven independently built parts (unspecified parts are preserved)
        let material = createPBRMaterial(for: design)
        eyewearRoot.addChildNode(buildFrontNode(design: design, material: material))     // 1. front
        eyewearRoot.addChildNode(buildBridgeNode(design: design, material: material))    // 2. bridge
        eyewearRoot.addChildNode(buildTemplesNode(design: design, material: material))   // 3. temples
        eyewearRoot.addChildNode(buildEndpieceNode(design: design, material: material))  // 4. endpiece
        eyewearRoot.addChildNode(buildNosePadsNode(design: design))                      // 5. nose pads
        eyewearRoot.addChildNode(buildHingesNode(design: design))                        // 6. hinges
        eyewearRoot.addChildNode(buildRimDetailNode(design: design, material: material)) // 7. rim detail
        eyewearRoot.addChildNode(buildLensesNode(design: design))                        // lenses

        scene.rootNode.addChildNode(eyewearRoot)

        // 5. Render a transparent glasses layer
        // FIXED: SCNRenderer ignores scene cameras unless pointOfView is set.
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = scene
        renderer.pointOfView = cameraNode
        let glassesLayer = renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)

        // 6. Composite with a soft skin shadow via CoreImage
        return compositeWithSkinShadow(baseImage: baseImage, glassesLayer: glassesLayer)
    }

    /// Normalized top-left-origin pupil midpoint -> SceneKit scene coordinates (y up).
    private func anchor(for metrics: FaceMetrics, in size: CGSize) -> SCNVector3 {
        let midX = (metrics.leftPupil.x + metrics.rightPupil.x) * 0.5
        let midY = (metrics.leftPupil.y + metrics.rightPupil.y) * 0.5
        // The camera is centred on (width/2, height/2) in a y-up world whose
        // vertical span equals the image height, so image y must be flipped.
        let sceneY = size.height - (midY * size.height)
        return SCNVector3(Float(midX * size.width), Float(sceneY), 0)
    }

    private func createPBRMaterial(for design: EyewearDesign) -> SCNMaterial {
        let mat = SCNMaterial()
        mat.lightingModel = .physicallyBased
        let frameColor = UIColor(hex: design.colorHex)
        mat.diffuse.contents = frameColor

        switch design.material {
        case "titanium", "betaTitanium", "stainless":
            mat.metalness.contents = 0.9
            mat.roughness.contents = (design.finish == "matte" || design.finish == "hairline") ? 0.45 : 0.15
        case "acetate", "tr90":
            mat.metalness.contents = 0.0
            mat.roughness.contents = (design.finish == "matte") ? 0.6 : 0.1
            // FIXED: a hex string never contains "clear". Clear frames are
            // detected by the color's alpha instead.
            mat.transparency = frameColor.isEffectivelyClear ? 0.75 : 1.0
        case "wood":
            mat.metalness.contents = 0.0
            mat.roughness.contents = 0.75
        default: // combination and anything unknown
            mat.roughness.contents = 0.25
        }
        return mat
    }

    private func compositeWithSkinShadow(baseImage: UIImage, glassesLayer: UIImage) -> UIImage {
        guard let baseCI = CIImage(image: baseImage),
              let glassesCI = CIImage(image: glassesLayer) else { return baseImage }

        let extent = baseCI.extent
        // Shadow: glasses alpha, shifted down, blurred, black at 28% alpha.
        // FIXED: gaussian blur expands/shifts the extent, so crop back to the
        // base extent before compositing or the result can drift / clip.
        let shadowOffset = glassesCI.transformed(by: CGAffineTransform(translationX: 0, y: -6))
        let blurredShadow = shadowOffset
            .applyingGaussianBlur(sigma: 8.0)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0.28)
            ])
            .cropped(to: extent)

        let withShadow = blurredShadow.composited(over: baseCI)
        let finalCI = glassesCI.cropped(to: extent).composited(over: withShadow)

        let context = CIContext()
        guard let outCG = context.createCGImage(finalCI, from: extent) else { return baseImage }
        return UIImage(cgImage: outCG, scale: baseImage.scale, orientation: baseImage.imageOrientation)
    }

    // MARK: - Part builders (Phase 3 stubs: empty but named nodes)
    // Each builder must read ONLY its own part parameters on EyewearDesign,
    // so editing one part never rebuilds or alters the others.
    private func namedStub(_ name: String) -> SCNNode { let n = SCNNode(); n.name = name; return n }
    private func buildFrontNode(design: EyewearDesign, material: SCNMaterial) -> SCNNode { namedStub("front") }
    private func buildBridgeNode(design: EyewearDesign, material: SCNMaterial) -> SCNNode { namedStub("bridge") }
    private func buildTemplesNode(design: EyewearDesign, material: SCNMaterial) -> SCNNode { namedStub("temples") }
    private func buildEndpieceNode(design: EyewearDesign, material: SCNMaterial) -> SCNNode { namedStub("endpiece") }
    private func buildNosePadsNode(design: EyewearDesign) -> SCNNode { namedStub("nosePads") }
    private func buildHingesNode(design: EyewearDesign) -> SCNNode { namedStub("hinges") }
    private func buildRimDetailNode(design: EyewearDesign, material: SCNMaterial) -> SCNNode { namedStub("rimDetail") }
    private func buildLensesNode(design: EyewearDesign) -> SCNNode { namedStub("lenses") }
}
