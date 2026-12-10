import SwiftUI

/// 4-axis radar chart drawn with SwiftUI Path (no external dependencies).
struct RadarChartView: View {
    /// Values 0-100 in order: harmony, size, materialColor, impression.
    let values: [Double]
    let labels = ["調和", "サイズ", "素材・色", "印象"]

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let centre = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = side / 2 - 34
            ZStack {
                Canvas { context, _ in
                    // Grid rings at 25/50/75/100
                    for fraction in [0.25, 0.5, 0.75, 1.0] {
                        context.stroke(polygon(centre: centre, radius: radius * fraction, values: [100, 100, 100, 100]),
                                       with: .color(.secondary.opacity(0.3)), lineWidth: 1)
                    }
                    // Axes
                    for i in 0..<4 {
                        let end = point(centre: centre, radius: radius, index: i, value: 100)
                        var axis = Path()
                        axis.move(to: centre); axis.addLine(to: end)
                        context.stroke(axis, with: .color(.secondary.opacity(0.3)), lineWidth: 1)
                    }
                    // Value polygon
                    let valuePath = polygon(centre: centre, radius: radius, values: values)
                    context.fill(valuePath, with: .color(.accentColor.opacity(0.25)))
                    context.stroke(valuePath, with: .color(.accentColor), lineWidth: 2)
                }
                ForEach(0..<4, id: \.self) { i in
                    let p = point(centre: centre, radius: radius + 20, index: i, value: 100)
                    Text(labels[i]).font(.caption.bold())
                        .position(x: p.x, y: p.y)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func angle(for index: Int) -> Double {
        // Start at top, clockwise.
        -Double.pi / 2 + Double(index) * Double.pi / 2
    }
    private func point(centre: CGPoint, radius: Double, index: Int, value: Double) -> CGPoint {
        let r = radius * value / 100
        return CGPoint(x: centre.x + CGFloat(cos(angle(for: index)) * r),
                       y: centre.y + CGFloat(sin(angle(for: index)) * r))
    }
    private func polygon(centre: CGPoint, radius: Double, values: [Double]) -> Path {
        var path = Path()
        for i in 0..<4 {
            let p = point(centre: centre, radius: radius, index: i, value: values[i])
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

/// AI diagnosis for one design (Phase 4-①).
/// If face metrics are unavailable, explains that instead of inventing scores.
struct DiagnosisDetailView: View {
    let design: EyewearDesign
    let metrics: FaceMetrics?
    let confidenceScore: Double
    let desiredImpressions: [String]

    private var result: DiagnosisResult? {
        metrics.map { DiagnosisScoreCalculator.evaluate(metrics: $0, design: design, desiredImpressions: desiredImpressions) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let result {
                    if DiagnosisScoreCalculator.isLowConfidence(confidenceScore) {
                        Label("写真条件により分析の信頼度が低いため、参考値としてご覧ください（信頼度 \(Int(confidenceScore * 100))%）。",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).padding(12)
                            .background(Color.orange.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(result.total)").font(.system(size: 52, weight: .bold))
                        Text("/ 100 総合点").foregroundStyle(.secondary)
                        Spacer()
                        Text(design.baseShapeValue.label).font(.headline)
                    }
                    RadarChartView(values: [Double(result.harmony), Double(result.size),
                                            Double(result.materialColor), Double(result.impression)])
                        .frame(height: 240)
                    scoreBar("顔との調和（25%）", result.harmony)
                    scoreBar("サイズバランス（25%）", result.size)
                    scoreBar("カラー・素材の調和（25%）", result.materialColor)
                    scoreBar("希望する印象との一致（25%）", result.impression)

                    Text("根拠").font(.headline)
                    ForEach(result.allReasons, id: \.category) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.category).font(.subheadline.bold())
                            ForEach(entry.reasons, id: \.self) {
                                Text($0).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    Label("顔分析がまだないため、スコアを計算できません。先に顔写真のセットアップと分析を行ってください。",
                          systemImage: "person.crop.rectangle.badge.plus")
                        .font(.footnote)
                    NavigationLink("顔写真をセットアップする") { FaceSetupView() }
                }

                Text("※スコアは明示したスタイリング基準に基づく参考評価であり、科学的に確立された客観的な美的尺度ではありません")
                    .font(.caption).foregroundStyle(.secondary)
                Text("写真1枚から、実際の掛け心地・重量感は確定できません。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .navigationTitle("AI診断")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func scoreBar(_ title: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text("\(value)").font(.subheadline.bold().monospacedDigit())
            }
            ProgressView(value: Double(value), total: 100).tint(.accentColor)
        }
    }
}
