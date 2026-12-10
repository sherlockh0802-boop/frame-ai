import Foundation

// Each of the 7 parts is edited independently. They are Codable value types,
// encoded to Data on EyewearDesign so a part can evolve without a schema migration
// for every small parameter addition.

struct FrontPartParameters: Codable, Equatable {
    var shapeAdjustment: String = "standard"   // e.g. standard / lifted / lowered
    var widthAdjustment: Double = 0             // mm, relative to base shape
    var heightAdjustment: Double = 0            // mm
    var tiltAngle: Double = 0                   // degrees (pantoscopic tilt)
}

struct BridgePartParameters: Codable, Equatable {
    var shape: String = "standard"              // standard / keyhole / saddle
    var width: Double = 18                      // mm
    var height: Double = 0                      // mm, relative offset
}

struct TemplePartParameters: Codable, Equatable {
    var thickness: String = "standard"          // thin / standard / thick
    var design: String = "standard"             // standard / slim / wide / carved
    var length: Double = 145                    // mm
}

struct EndpiecePartParameters: Codable, Equatable {
    var design: String = "standard"             // standard / angular / rounded
    var decoration: String = "none"             // none / rivet / logo / engraving
    var width: Double = 0                       // mm, relative offset
}

struct NosePadPartParameters: Codable, Equatable {
    var type: String = "integrated"             // integrated / adjustable / silicone / metal
    var colorHex: String = "#00000000"          // transparent by default
    var size: String = "standard"               // small / standard / large
}

struct HingePartParameters: Codable, Equatable {
    var colorHex: String = "#C0C0C0"
    var specification: String = "standard"      // standard / spring / barrel5 / barrel7
    var isExposed: Bool = true
}

struct RimDetailPartParameters: Codable, Equatable {
    var detail: String = "standard"             // standard / grooved / bevelled
    var edging: String = "none"                 // none / metalLine / colorLine
    var grooveColorHex: String? = nil
}
