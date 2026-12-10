import Foundation
import SwiftData

@Model
final class EyewearDesign {
    @Attribute(.unique) var id: UUID
    var name: String
    var baseShape: String
    var rimType: String
    var rimThickness: String

    // 7 independently editable parts, stored as JSON Data (see PartParameters.swift)
    var frontPartData: Data
    var bridgePartData: Data
    var templePartData: Data
    var endpiecePartData: Data
    var nosePadPartData: Data
    var hingePartData: Data
    var rimDetailPartData: Data

    var material: String
    var colorHex: String
    var finish: String
    var pattern: String
    var patternIntensity: Double

    var lensColor: String
    var lensOpacity: Double
    var lensGradient: Bool
    var lensMirror: Bool

    init(id: UUID = UUID(), name: String,
         baseShape: BaseShape = .wellington, rimType: RimType = .fullRim, rimThickness: RimThickness = .standard,
         frontPart: FrontPartParameters = .init(), bridgePart: BridgePartParameters = .init(),
         templePart: TemplePartParameters = .init(), endpiecePart: EndpiecePartParameters = .init(),
         nosePadPart: NosePadPartParameters = .init(), hingePart: HingePartParameters = .init(),
         rimDetailPart: RimDetailPartParameters = .init(),
         material: EyewearMaterial = .acetate, colorHex: String = "#1A1A1A",
         finish: EyewearFinish = .matte, pattern: EyewearPattern = .none, patternIntensity: Double = 0,
         lensColor: String = "clear", lensOpacity: Double = 0, lensGradient: Bool = false, lensMirror: Bool = false) {
        self.id = id; self.name = name
        self.baseShape = baseShape.rawValue; self.rimType = rimType.rawValue; self.rimThickness = rimThickness.rawValue
        self.frontPartData = Self.encode(frontPart); self.bridgePartData = Self.encode(bridgePart)
        self.templePartData = Self.encode(templePart); self.endpiecePartData = Self.encode(endpiecePart)
        self.nosePadPartData = Self.encode(nosePadPart); self.hingePartData = Self.encode(hingePart)
        self.rimDetailPartData = Self.encode(rimDetailPart)
        self.material = material.rawValue; self.colorHex = colorHex; self.finish = finish.rawValue
        self.pattern = pattern.rawValue; self.patternIntensity = min(max(patternIntensity, 0), 1)
        self.lensColor = lensColor; self.lensOpacity = min(max(lensOpacity, 0), 1)
        self.lensGradient = lensGradient; self.lensMirror = lensMirror
    }

    // MARK: Typed accessors
    var baseShapeValue: BaseShape { BaseShape(rawValue: baseShape) ?? .wellington }
    var materialValue: EyewearMaterial { EyewearMaterial(rawValue: material) ?? .acetate }
    var finishValue: EyewearFinish { EyewearFinish(rawValue: finish) ?? .matte }

    var frontPart: FrontPartParameters { get { Self.decode(frontPartData) ?? .init() } set { frontPartData = Self.encode(newValue) } }
    var bridgePart: BridgePartParameters { get { Self.decode(bridgePartData) ?? .init() } set { bridgePartData = Self.encode(newValue) } }
    var templePart: TemplePartParameters { get { Self.decode(templePartData) ?? .init() } set { templePartData = Self.encode(newValue) } }
    var endpiecePart: EndpiecePartParameters { get { Self.decode(endpiecePartData) ?? .init() } set { endpiecePartData = Self.encode(newValue) } }
    var nosePadPart: NosePadPartParameters { get { Self.decode(nosePadPartData) ?? .init() } set { nosePadPartData = Self.encode(newValue) } }
    var hingePart: HingePartParameters { get { Self.decode(hingePartData) ?? .init() } set { hingePartData = Self.encode(newValue) } }
    var rimDetailPart: RimDetailPartParameters { get { Self.decode(rimDetailPartData) ?? .init() } set { rimDetailPartData = Self.encode(newValue) } }

    // MARK: Validation
    func validate() throws {
        try MaterialFinishValidator.validate(material: materialValue, finish: finishValue)
    }

    /// Call before saving after a material/finish edit. Returns false and changes nothing if incompatible.
    @discardableResult
    func updateMaterialAndFinish(material newMaterial: EyewearMaterial, finish newFinish: EyewearFinish) -> Bool {
        guard MaterialFinishValidator.isCompatible(material: newMaterial, finish: newFinish) else { return false }
        material = newMaterial.rawValue; finish = newFinish.rawValue; return true
    }

    private static func encode<T: Codable>(_ value: T) -> Data { (try? JSONEncoder().encode(value)) ?? Data() }
    private static func decode<T: Codable>(_ data: Data) -> T? { try? JSONDecoder().decode(T.self, from: data) }
}
