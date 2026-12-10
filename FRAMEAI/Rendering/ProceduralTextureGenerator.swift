import UIKit

/// Procedural frame textures. Deterministic: the same design always produces
/// the same texture (seeded by colour + pattern), which the spec's
/// reproducibility requirement depends on — no random-per-render patterns.
enum ProceduralTextureGenerator {
    static let textureSize = CGSize(width: 256, height: 256)

    /// Returns nil for pattern == .none (caller uses the plain colour).
    static func texture(for design: EyewearDesign) -> UIImage? {
        let pattern = EyewearPattern(rawValue: design.pattern) ?? .none
        guard pattern != .none, design.patternIntensity > 0.01 else { return nil }
        let base = UIColor(hex: design.colorHex)
        let seed = UInt64(abs((design.colorHex + design.pattern).hashValue))
        var rng = SeededGenerator(seed: seed == 0 ? 1 : seed)
        let intensity = CGFloat(min(max(design.patternIntensity, 0), 1))

        let renderer = UIGraphicsImageRenderer(size: textureSize)
        return renderer.image { ctx in
            let cg = ctx.cgContext
            base.setFill()
            cg.fill(CGRect(origin: .zero, size: textureSize))
            switch pattern {
            case .tortoiseshell:
                // Amber / dark-brown blobs of varying size.
                for _ in 0..<70 {
                    let r = CGFloat(rng.next(max: 46)) + 8
                    let x = CGFloat(rng.next(max: 256)), y = CGFloat(rng.next(max: 256))
                    let dark = rng.next(max: 2) == 0
                    (dark ? UIColor(red: 0.16, green: 0.09, blue: 0.03, alpha: 1)
                          : UIColor(red: 0.85, green: 0.55, blue: 0.2, alpha: 1))
                        .withAlphaComponent(0.35 * intensity).setFill()
                    cg.fillEllipse(in: CGRect(x: x - r / 2, y: y - r / 2, width: r, height: r * 0.75))
                }
            case .marble:
                // Light veins wandering across a darker base.
                UIColor.white.withAlphaComponent(0.28 * intensity).setStroke()
                for _ in 0..<9 {
                    let path = UIBezierPath()
                    var y = CGFloat(rng.next(max: 256))
                    path.move(to: CGPoint(x: -10, y: y))
                    for x in stride(from: 0.0, through: 266.0, by: 38.0) {
                        y += CGFloat(rng.next(max: 25)) - 12
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                    path.lineWidth = CGFloat(rng.next(max: 3)) + 0.6
                    path.stroke()
                }
            case .stripe:
                let stripeWidth = 10 + CGFloat(rng.next(max: 14))
                var x: CGFloat = 0
                var toggle = false
                while x < textureSize.width {
                    if toggle {
                        UIColor.white.withAlphaComponent(0.22 * intensity).setFill()
                        cg.fill(CGRect(x: x, y: 0, width: stripeWidth / 2, height: textureSize.height))
                    }
                    x += stripeWidth; toggle.toggle()
                }
            case .woodgrain:
                // Sine-warped horizontal grain lines.
                UIColor(red: 0.25, green: 0.15, blue: 0.07, alpha: 1)
                    .withAlphaComponent(0.4 * intensity).setStroke()
                for row in stride(from: 4.0, through: 252.0, by: 9.0) {
                    let path = UIBezierPath()
                    for x in stride(from: 0.0, through: 256.0, by: 8.0) {
                        let y = row + sin((x / 256) * .pi * 3 + row) * 2.2
                        if x == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    path.lineWidth = 1.1; path.stroke()
                }
            case .twoTone:
                // Upper half darker, lower half lighter (temple/front two-tone).
                base.withAlphaComponent(1).setFill()
                cg.fill(CGRect(origin: .zero, size: textureSize))
                UIColor.black.withAlphaComponent(0.28 * intensity).setFill()
                cg.fill(CGRect(x: 0, y: 0, width: textureSize.width, height: textureSize.height / 2))
                UIColor.white.withAlphaComponent(0.18 * intensity).setFill()
                cg.fill(CGRect(x: 0, y: textureSize.height / 2, width: textureSize.width, height: textureSize.height / 2))
            case .gradient:
                let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                          colors: [base.cgColor,
                                                   base.withAlphaComponent(0.55).cgColor] as CFArray,
                                          locations: [0, 1])!
                cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0),
                                      end: CGPoint(x: textureSize.width, y: textureSize.height), options: [])
            case .none:
                break
            }
        }
    }
}

/// Small deterministic PRNG (SplitMix-style LCG) for seeded patterns.
struct SeededGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next(max: Int) -> Int {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Int((state >> 33) % UInt64(Swift.max(1, max)))
    }
}
