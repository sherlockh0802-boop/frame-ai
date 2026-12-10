import UIKit

/// Try-on image generation, abstracted so the renderer can be swapped:
/// - Phase 2: `BezierTryOnRenderer` (lightweight CoreGraphics / bezier composite)
/// - Phase 3: `SceneKitTryOnRenderer` (SceneKit / PBR, wraps TryOnRenderEngine)
/// Views depend only on this protocol, never on a concrete engine.
protocol TryOnRenderingProtocol {
    /// - Parameters:
    ///   - baseImage: the user's face photo, or nil to render on a sample silhouette.
    ///   - metrics: face metrics, or nil to use a centred default fit.
    ///   - design: the eyewear design to draw.
    /// - Returns: a composited preview image. Never fails: with no photo and
    ///   no metrics it still renders the design on the silhouette.
    func render(baseImage: UIImage?, metrics: FaceMetrics?, design: EyewearDesign) -> UIImage
}

/// Phase 3 adapter: delegates to SceneKitTryOnEngine (the procedural 7-part
/// SceneKit engine). Kept as a thin wrapper so call sites typed against
/// TryOnRenderingProtocol never change.
struct SceneKitTryOnRenderer: TryOnRenderingProtocol {
    private let engine = SceneKitTryOnEngine()
    func render(baseImage: UIImage?, metrics: FaceMetrics?, design: EyewearDesign) -> UIImage {
        engine.render(baseImage: baseImage, metrics: metrics, design: design)
    }
}
