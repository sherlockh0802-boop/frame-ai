import SwiftUI
import UIKit

/// Analysis result with the required simple / detailed switch.
/// Simple: summary cards + a low-confidence warning banner.
/// Detailed: relative ratios, a landmark overlay, the basis for each value,
/// and the confidence score. The fit disclaimer is shown in BOTH modes.
struct FaceAnalysisDetailView: View {
    let analysis: FaceAnalysis
    let image: UIImage?
    @State private var mode: Mode = .simple
    enum Mode: String, CaseIterable { case simple = "簡易表示", detailed = "詳細表示" }

    private var ratios: FaceRatioDataPhase2? { analysis.phase2Ratios }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("表示", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                if analysis.confidenceScore < 0.6 {
                    Label("信頼度が低めです（\(Int(analysis.confidenceScore * 100))%）。写真の状態によって診断の確度が下がります。明るい場所で正面から撮り直すと改善します。",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote).padding(12)
                        .background(Color.orange.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                if mode == .simple { simpleContent } else { detailedContent }

                Label("写真1枚から、実際の掛け心地・鼻パッドの圧迫・耳への当たり・重量感は確定できません。これらは実物での確認が必要です。数値はすべて顔幅を基準にした相対比率で、実寸（mm）ではありません。",
                      systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(12).background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .padding(16)
        }
        .navigationTitle("分析結果")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Simple

    private var simpleContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let ratios {
                summaryCard(title: "顔のかたち", lines: faceShapeLines(ratios))
                summaryCard(title: "目元のバランス", lines: eyeLines(ratios))
                summaryCard(title: "撮影状態", lines: captureLines(ratios))
            } else {
                Text("比率データが読み取れませんでした。").foregroundStyle(.secondary)
            }
            summaryCard(title: "信頼度", lines: ["この分析の信頼度は \(Int(analysis.confidenceScore * 100))% です（分析バージョン \(analysis.analysisVersion)）。"])
        }
    }

    private func summaryCard(title: String, lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            ForEach(lines, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14).background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func faceShapeLines(_ r: FaceRatioDataPhase2) -> [String] {
        var lines: [String] = []
        if r.faceAspectRatio > 1.35 { lines.append("縦長寄りの輪郭です。縦幅のあるフレームがバランスを取りやすい傾向です。") }
        else if r.faceAspectRatio < 1.15 { lines.append("横幅感のある輪郭です。すっきりしたラインのフレームが合わせやすい傾向です。") }
        else { lines.append("標準的な縦横バランスの輪郭です。幅広い形状が合わせやすい傾向です。") }
        if r.jawTaperRatio > 0.82 { lines.append("顎まわりがしっかりした輪郭です。曲線的なフレームで印象が和らぎます。") }
        else if r.jawTaperRatio < 0.62 { lines.append("顎まわりがシャープな輪郭です。直線的なフレームとも好相性です。") }
        return lines
    }

    private func eyeLines(_ r: FaceRatioDataPhase2) -> [String] {
        var lines: [String] = []
        lines.append("瞳孔間距離は顔幅の約 \(Int(r.pdRatio * 100))% の位置関係です（相対比率）。")
        if r.browToEyeRatio < 0.06 { lines.append("眉と目が近めです。極太フレームだと目元が重く見えることがあります。") }
        else { lines.append("眉と目の間隔は標準的です。") }
        return lines
    }

    private func captureLines(_ r: FaceRatioDataPhase2) -> [String] {
        var lines: [String] = []
        let yawDeg = Int(abs(r.yawRadians) * 57.3), rollDeg = Int(abs(r.rollRadians) * 57.3)
        lines.append("顔の向き：横 \(yawDeg)° / 傾き \(rollDeg)°（0°が正面）。")
        if r.brightness < 0.25 { lines.append("注意点：写真が暗めで、検出精度が下がっている可能性があります。") }
        if r.captureQuality == 0 { lines.append("注意点：画質スコアが取得できず、信頼度は推定値です。") }
        return lines
    }

    // MARK: - Detailed

    private var detailedContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let image, let landmarks = analysis.landmarks {
                Text("ランドマーク重ね合わせ").font(.headline)
                LandmarkOverlayView(image: image, points: landmarks.overlayPoints.map { CGPoint(x: $0.point.x, y: $0.point.y) })
                    .frame(maxWidth: .infinity)
                Text("目・眉・鼻の検出ポイントを写真上に表示しています（正規化座標）。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let r = ratios {
                Text("相対比率（顔幅 = 1.0）").font(.headline)
                ratioRow("顔の縦横比", r.faceAspectRatio, "顔の高さ ÷ 顔幅。写真の画素寸法で補正済み")
                ratioRow("瞳孔間距離比", r.pdRatio, "瞳孔間距離 ÷ 顔幅")
                ratioRow("眉―目の距離比", r.browToEyeRatio, "眉と目の距離 ÷ 顔の高さ")
                ratioRow("輪郭のシャープさ（顎/頬）", r.jawTaperRatio, "下顔の輪郭幅 ÷ 頬の最大幅。1に近いほどベース型寄り")
                ratioRow("Yaw（横向き）", r.yawRadians * 57.3, "単位は度。0が正面", suffix: "°")
                ratioRow("Roll（傾き）", r.rollRadians * 57.3, "単位は度。0が水平", suffix: "°")
                ratioRow("撮影品質（Vision）", r.captureQuality, "faceCaptureQuality。取得できなかった場合は 0")
                ratioRow("明るさ", r.brightness, "画像全体の平均輝度")
            }
            Text("信頼度スコア：\(Int(analysis.confidenceScore * 100))%").font(.headline)
            Text("検出の確からしさと撮影品質から算出し、顔の角度が大きいほど下がります。特徴量はすべて端末内で計算され、写真が外部に送信されることはありません。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func ratioRow(_ title: String, _ value: Double, _ basis: String, suffix: String = "") -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(String(format: "%.3f", value) + suffix).font(.subheadline.monospacedDigit().bold())
            }
            Text(basis).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

/// Draws normalized (top-left origin) landmark points over the photo.
struct LandmarkOverlayView: View {
    let image: UIImage
    let points: [CGPoint]
    var body: some View {
        Image(uiImage: image).resizable().scaledToFit()
            .overlay {
                GeometryReader { geo in
                    Canvas { context, _ in
                        for point in points {
                            let rect = CGRect(x: point.x * geo.size.width - 3, y: point.y * geo.size.height - 3,
                                              width: 6, height: 6)
                            context.fill(Path(ellipseIn: rect), with: .color(.orange))
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
