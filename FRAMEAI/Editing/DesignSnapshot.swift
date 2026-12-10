import Foundation

/// Value-type copy of every stored field of an EyewearDesign.
/// Undo/Redo and presets operate on snapshots, never on live references,
/// so a restore is exact — including the 7 part blobs.
struct EyewearDesignSnapshot: Equatable {
    var name: String
    var baseShape: String
    var rimType: String
    var rimThickness: String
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

    init(_ d: EyewearDesign) {
        name = d.name; baseShape = d.baseShape; rimType = d.rimType; rimThickness = d.rimThickness
        frontPartData = d.frontPartData; bridgePartData = d.bridgePartData; templePartData = d.templePartData
        endpiecePartData = d.endpiecePartData; nosePadPartData = d.nosePadPartData
        hingePartData = d.hingePartData; rimDetailPartData = d.rimDetailPartData
        material = d.material; colorHex = d.colorHex; finish = d.finish
        pattern = d.pattern; patternIntensity = d.patternIntensity
        lensColor = d.lensColor; lensOpacity = d.lensOpacity; lensGradient = d.lensGradient; lensMirror = d.lensMirror
    }

    func apply(to d: EyewearDesign) {
        d.name = name; d.baseShape = baseShape; d.rimType = rimType; d.rimThickness = rimThickness
        d.frontPartData = frontPartData; d.bridgePartData = bridgePartData; d.templePartData = templePartData
        d.endpiecePartData = endpiecePartData; d.nosePadPartData = nosePadPartData
        d.hingePartData = hingePartData; d.rimDetailPartData = rimDetailPartData
        d.material = material; d.colorHex = colorHex; d.finish = finish
        d.pattern = pattern; d.patternIntensity = patternIntensity
        d.lensColor = lensColor; d.lensOpacity = lensOpacity; d.lensGradient = lensGradient; d.lensMirror = lensMirror
    }

    /// A detached (not inserted into any ModelContext) working copy.
    /// The Studio edits this, so editing a seed template never mutates the
    /// template in the gallery. Saving inserts a NEW design built from it.
    func makeDesign() -> EyewearDesign {
        let d = EyewearDesign(name: name)
        apply(to: d)
        return d
    }
}
