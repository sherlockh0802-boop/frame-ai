import Foundation

extension EyewearDesign {
    /// Frame front width as a ratio of face width, derived for scoring/rendering.
    ///
    /// The Phase 1 model deliberately has no stored `frontPartWidthRatio`:
    /// the front width is `base front width + frontPart.widthAdjustment (mm)`.
    /// Assuming a nominal front width of 133 mm and a nominal face width of 140 mm,
    /// the base ratio is ≈ 0.95 and each +1 mm of adjustment adds ≈ 1/140.
    /// If Phase 2 measures a real face width, pass it explicitly instead of
    /// relying on the nominal value.
    var frontPartWidthRatio: Double {
        frontPartWidthRatio(faceWidthMM: 140)
    }

    func frontPartWidthRatio(faceWidthMM: Double) -> Double {
        let nominalFrontWidthMM = 133.0
        guard faceWidthMM > 0 else { return 0.95 }
        return (nominalFrontWidthMM + frontPart.widthAdjustment) / faceWidthMM
    }
}
