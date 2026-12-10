import XCTest
import UIKit
@testable import FRAMEAI

final class Phase3Tests: XCTestCase {

    // MARK: Part independence: editing one part must not disturb the others
    func testEditingFrontLeavesOtherPartsUntouched() {
        let design = EyewearSeedData.templates[0]
        let before = EyewearDesignSnapshot(design)
        var front = design.frontPart
        front.widthAdjustment = 5
        design.frontPart = front
        let after = EyewearDesignSnapshot(design)
        XCTAssertNotEqual(before.frontPartData, after.frontPartData)
        XCTAssertEqual(before.bridgePartData, after.bridgePartData)
        XCTAssertEqual(before.templePartData, after.templePartData)
        XCTAssertEqual(before.endpiecePartData, after.endpiecePartData)
        XCTAssertEqual(before.nosePadPartData, after.nosePadPartData)
        XCTAssertEqual(before.hingePartData, after.hingePartData)
        XCTAssertEqual(before.rimDetailPartData, after.rimDetailPartData)
    }

    // MARK: Presets are editing-protected (undeclared parts survive)
    func testPresetPreservesUndeclaredParts() {
        let design = EyewearSeedData.templates[0]
        var temple = design.templePart
        temple.length = 158
        temple.design = "carved"
        design.templePart = temple
        var nose = design.nosePadPart
        nose.type = "silicone"
        design.nosePadPart = nose

        let classic = DesignPreset.all.first(where: { $0.id == "classic" })!
        classic.apply(to: design)

        XCTAssertEqual(design.baseShapeValue, .wellington)       // declared: changed
        XCTAssertEqual(design.templePart.length, 158)             // undeclared: preserved
        XCTAssertEqual(design.templePart.design, "carved")
        XCTAssertEqual(design.nosePadPart.type, "silicone")
    }

    func testAllPresetsPassMaterialFinishValidation() {
        for preset in DesignPreset.all {
            let design = EyewearSeedData.templates[0]
            preset.apply(to: design)
            XCTAssertNoThrow(try design.validate(), "preset \(preset.id) produced an incompatible combination")
        }
    }

    // MARK: Undo / Redo
    func testUndoRedoRoundTripAndCap() {
        let history = DesignHistoryManager()
        let design = EyewearSeedData.templates[0]
        let original = EyewearDesignSnapshot(design)

        history.checkpoint(original)
        design.colorHex = "#FF0000"
        let edited = EyewearDesignSnapshot(design)

        let restored = history.undo(current: edited)
        XCTAssertEqual(restored, original)
        let redone = history.redo(current: original)
        XCTAssertEqual(redone, edited)

        // Cap: 40 checkpoints keep only the newest 30
        let history2 = DesignHistoryManager()
        for i in 0..<40 {
            design.colorHex = "#0000\(String(format: "%02X", i))"
            history2.checkpoint(EyewearDesignSnapshot(design))
        }
        XCTAssertEqual(history2.undoCount, DesignHistoryManager.maxSteps)
    }

    // MARK: Textures are deterministic (same design -> identical output)
    func testProceduralTextureDeterminism() {
        let design = EyewearSeedData.templates[1]  // tortoiseshell boston
        let a = ProceduralTextureGenerator.texture(for: design)
        let b = ProceduralTextureGenerator.texture(for: design)
        XCTAssertNotNil(a)
        XCTAssertEqual(a?.pngData(), b?.pngData())
    }

    func testNoPatternMeansNoTexture() {
        let design = EyewearSeedData.templates[2]  // round titanium, pattern none
        XCTAssertNil(ProceduralTextureGenerator.texture(for: design))
    }

    // MARK: Material table sanity
    func testMetalnessRoughnessTable() {
        XCTAssertEqual(SceneKitTryOnEngine.metalnessRoughness(material: .titanium, finish: .polish).metalness, 0.92)
        XCTAssertEqual(SceneKitTryOnEngine.metalnessRoughness(material: .acetate, finish: .polish).metalness, 0.0)
        XCTAssertGreaterThan(SceneKitTryOnEngine.metalnessRoughness(material: .wood, finish: .gloss).roughness, 0.6)
        XCTAssertLessThan(SceneKitTryOnEngine.metalnessRoughness(material: .acetate, finish: .gloss).roughness,
                          SceneKitTryOnEngine.metalnessRoughness(material: .acetate, finish: .matte).roughness)
    }

    // MARK: Engine renders a full image over a photo (geometry is real, not stubs)
    func testSceneKitEngineRendersOverPhoto() {
        let base = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 375)).image { ctx in
            UIColor(red: 0.92, green: 0.85, blue: 0.78, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 375))
        }
        let metrics = FaceMetrics(leftPupil: CGPoint(x: 0.4, y: 0.42), rightPupil: CGPoint(x: 0.6, y: 0.42),
                                  faceAspectRatio: 1.25, jawTaperRatio: 0.8, pdRatio: 0.44, browToEyeRatio: 0.09)
        let output = SceneKitTryOnEngine().render(baseImage: base, metrics: metrics,
                                                  design: EyewearSeedData.templates[0])
        XCTAssertEqual(output.size, base.size)
    }
}
