import SwiftUI
import SwiftData

/// AI STYLIST commentary + one-tap improvements with Before/After comparison.
/// - Nothing is applied without an explicit tap on "この改善案を適用".
/// - Applying first pushes the current state onto a DesignHistoryManager,
///   so one tap on Undo restores it, and re-diagnosis is offered right there.
/// - Before and After are rendered with the SAME engine, photo and size,
///   so the comparison is apples-to-apples; a swipe slider reveals After.
struct ImprovementComparisonView: View {
    @Query(sort: \FacePhotoSet.capturedAt, order: .reverse) private var photoSets: [FacePhotoSet]
    @Query private var analyses: [FaceAnalysis]
    @Query(sort: \ConsentRecord.updatedAt) private var consentRecords: [ConsentRecord]
    @Query private var profiles: [UserProfile]

    @State private var working: EyewearDesign
    @State private var history = DesignHistoryManager()
    @State private var selectedSuggestion: ImprovementSuggestion?
    @State private var beforeImage: UIImage?
    @State private var afterImage: UIImage?
    @State private var swipeFraction: Double = 0.5
    @State private var commentary: String = ""
    @State private var commentarySource: AIStylistSource = .local
    @State private var appliedMessage: String?
    @State private var revision = 0

    private let engine = SceneKitTryOnEngine()
    private let service = AIStylistService.makeDefault()

    init(design: EyewearDesign) {
        _working = State(initialValue: EyewearDesignSnapshot(design).makeDesign())
    }

    private var frontPhotoSet: FacePhotoSet? { photoSets.first(where: { $0.angleType == "front" }) ?? photoSets.first }
    private var faceImage: UIImage? { frontPhotoSet.flatMap { LocalPhotoStore.load(relativePath: $0.localImagePath) } }
    private var currentAnalysis: FaceAnalysis? {
        guard let set = frontPhotoSet else { return nil }
        return analyses.first(where: { $0.photoSetId == set.id })
    }
    private var metrics: FaceMetrics? { currentAnalysis?.metrics }
    private var result: DiagnosisResult? {
        metrics.map { DiagnosisScoreCalculator.evaluate(metrics: $0, design: working,
                                                        desiredImpressions: profiles.first?.desiredImpressions ?? []) }
    }
    private var suggestions: [ImprovementSuggestion] {
        guard let metrics, let result else { return [] }
        return service.improvements(metrics: metrics, design: working, result: result,
                                    desiredImpressions: profiles.first?.desiredImpressions ?? [])
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if metrics == nil {
                    Label("顔分析がないため、改善案を作れません。先に顔写真の分析を行ってください。", systemImage: "info.circle")
                        .font(.footnote)
                } else {
                    comparisonArea
                    stylistCard
                    suggestionsList
                    if let appliedMessage {
                        Label(appliedMessage, systemImage: "checkmark.circle").font(.footnote)
                        HStack {
                            Button("元に戻す（Undo）") { undo() }
                                .buttonStyle(.bordered)
                                .disabled(!history.canUndo)
                            if let metrics {
                                NavigationLink("適用後の状態で再診断") {
                                    DiagnosisDetailView(design: working, metrics: metrics,
                                                        confidenceScore: currentAnalysis?.confidenceScore ?? 0,
                                                        desiredImpressions: profiles.first?.desiredImpressions ?? [])
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle("AI STYLIST の改善案")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: revision) { await refresh() }
    }

    // MARK: - Before / After (same size, same position, swipe to compare)

    private var comparisonArea: some View {
        VStack(spacing: 6) {
            ZStack {
                if let beforeImage { Image(uiImage: beforeImage).resizable().scaledToFit() }
                if let afterImage {
                    Image(uiImage: afterImage).resizable().scaledToFit()
                        .mask(alignment: .leading) {
                            GeometryReader { geo in
                                Rectangle().frame(width: geo.size.width * swipeFraction)
                            }
                        }
                }
            }
            .frame(height: 300)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            HStack {
                Text("Before").font(.caption.bold())
                Slider(value: $swipeFraction, in: 0...1)
                Text("After").font(.caption.bold())
            }
            Text(selectedSuggestion.map { "プレビュー中：\($0.title)" } ?? "改善案を選ぶと After が表示されます")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: - Commentary

    private var stylistCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("AI STYLIST", systemImage: "sparkles").font(.headline)
                Spacer()
                Text(commentarySource.rawValue).font(.caption2).foregroundStyle(.secondary)
            }
            Text(commentary.isEmpty ? "解説を準備しています…" : commentary)
                .font(.subheadline)
            Text("解説は、同意がない限り端末内だけで生成されます（写真は送信されません）。")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14).background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var suggestionsList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ワンタップ改善案").font(.headline)
            if suggestions.isEmpty {
                Text("現在の状態で、明確に効く改善案はありませんでした。").font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(suggestions) { suggestion in
                VStack(alignment: .leading, spacing: 6) {
                    Text(suggestion.title).font(.subheadline.bold())
                    Text(suggestion.detail).font(.footnote).foregroundStyle(.secondary)
                    HStack {
                        Button(selectedSuggestion?.id == suggestion.id ? "プレビュー中" : "Before/Afterで見る") {
                            selectedSuggestion = suggestion
                            revision += 1
                        }
                        .buttonStyle(.bordered)
                        Button("この改善案を適用") { apply(suggestion) }
                            .buttonStyle(.borderedProminent)
                    }
                    .font(.footnote)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Color(.tertiarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            Text("適用は、あなたのタップがあったときだけ行われます。自動で上書きされることはありません。")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: - Actions

    private func apply(_ suggestion: ImprovementSuggestion) {
        history.checkpoint(EyewearDesignSnapshot(working))   // always Undo-able
        ImprovementApplier.apply(suggestion, to: working)
        selectedSuggestion = nil
        appliedMessage = "「\(suggestion.title)」を適用しました。"
        revision += 1
    }

    private func undo() {
        if let snapshot = history.undo(current: EyewearDesignSnapshot(working)) {
            snapshot.apply(to: working)
            appliedMessage = "適用前の状態に戻しました。"
            revision += 1
        }
    }

    private func refresh() async {
        guard let metrics, let result else { return }
        beforeImage = engine.render(baseImage: faceImage, metrics: metrics, design: working)
        if let selectedSuggestion {
            let afterDesign = EyewearDesignSnapshot(working).makeDesign()
            ImprovementApplier.apply(selectedSuggestion, to: afterDesign)
            afterImage = engine.render(baseImage: faceImage, metrics: metrics, design: afterDesign)
        } else {
            afterImage = beforeImage
        }
        let consent = ConsentRecord.latest(from: consentRecords)?.cloudAIConsent ?? false
        let output = await service.commentary(metrics: metrics, design: working, result: result,
                                              desiredImpressions: profiles.first?.desiredImpressions ?? [],
                                              cloudAIConsent: consent)
        commentary = output.text
        commentarySource = output.source
    }
}
