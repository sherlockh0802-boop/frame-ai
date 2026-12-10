import XCTest
@testable import FRAMEAI

final class MaterialFinishValidatorTests: XCTestCase {
    func testSpecExamplesAreRejected() {
        XCTAssertFalse(MaterialFinishValidator.isCompatible(material: .acetate, finish: .hairline))
        XCTAssertFalse(MaterialFinishValidator.isCompatible(material: .wood, finish: .gloss))
    }
    func testMetalHairlineIsAllowed() {
        XCTAssertTrue(MaterialFinishValidator.isCompatible(material: .titanium, finish: .hairline))
        XCTAssertTrue(MaterialFinishValidator.isCompatible(material: .stainless, finish: .hairline))
    }
    func testDesignUpdateRejectsIncompatible() {
        let design = EyewearDesign(name: "test", material: .titanium, finish: .hairline)
        XCTAssertFalse(design.updateMaterialAndFinish(material: .wood, finish: .gloss))
        XCTAssertEqual(design.materialValue, .titanium) // unchanged
    }
    func testDesiredImpressionsCap() {
        let profile = UserProfile()
        XCTAssertFalse(profile.setDesiredImpressions(["知的・スマート", "優しい・親しみやすい", "洗練・都会的", "信頼感・誠実"]))
        XCTAssertTrue(profile.setDesiredImpressions(["知的・スマート", "洗練・都会的"]))
        XCTAssertEqual(profile.desiredImpressions.count, 2)
    }
    func testSevenPartsRoundTrip() {
        var front = FrontPartParameters(); front.widthAdjustment = 2.5
        let design = EyewearDesign(name: "parts", frontPart: front)
        XCTAssertEqual(design.frontPart.widthAdjustment, 2.5)
        var bridge = design.bridgePart; bridge.shape = "keyhole"; design.bridgePart = bridge
        XCTAssertEqual(design.bridgePart.shape, "keyhole")
        XCTAssertEqual(design.frontPart.widthAdjustment, 2.5) // other parts untouched
    }
}
