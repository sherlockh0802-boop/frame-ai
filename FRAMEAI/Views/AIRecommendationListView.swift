import SwiftUI
import UIKit
import SwiftData

/// The 6-proposal screen (Phase 4-②③): 3 directions x 2, per-direction and
/// full regeneration, AI PICK, favourites, studio hand-off, and history.
/// Regeneration only ever INSERTS a new batch — existing designs,
/// recommendations and favourites are never deleted or modified.
struct AIRecommendationListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \AIRecommendation.createdAt, order: .reverse) private var recommendations: [AIRecommendation]
    @Query private var designs: [EyewearDesign]
    @Query private var collectionItems: [CollectionItem]
    @Query private var comparisonSets: [ComparisonSet]
    @Query(sort: \FacePhotoSet.capturedAt, order: .reverse) private var photoSets: [FacePhotoSet]
    @Query private var analyses: [FaceAnalysis]
    @Query private var profiles: [UserProfile]

    @State private var previews: [UUID: UIImage] = [:]
    @State private var rotation = 0
    @State private var showHistory = false
    @State private var studioDesign: EyewearDesign?
    @State private var notice: String?

    private let engine = SceneKitTryOnEngine()

    private var frontPhotoSet: FacePhotoSet? { photoSets.first(where: { $0.angleType == "front" }) ?? photoSets.first }
    private var faceImage: UIImage? { frontPhotoSet.flatMap { LocalPhotoStore.load(relativePath: $0.localImagePath) } }
    private var currentAnalysis: FaceAnalysis? {
        guard let set = frontPhotoSet else { return nil }
        return analyses.first(where: { $0.photoSetId == set.id })
    }
    private var metrics: FaceMetrics? { currentAnalysis?.metrics }
    private var confidence: Double { currentAnalysis?.confidenceScore ?? 0 }
    private var desiredImpressions: [String] { profiles.first?.desiredImpressions ?? [] }

    private var batches: [[AIRecommendation]] { RecommendationPersistence.batches(from: recommendations) }
    /// The visible set: the newest batch, supplemented per-direction from
    /// older batches. This is what makes per-direction regeneration work —
    /// a partial regeneration inserts a 2-item batch, and the kept directions
    /// are filled in from the previous batch instead of vanishing.
    private var currentBatch: [AIRecommendation] {
        var result: [AIRecommendation] = []
        var filledDirections = Set<String>()
        for batch in batches {
            for direction in ["BEST_MATCH", "YOUR_STYLE", "BALANCED"] where !filledDirections.contains(direction) {
                let recs = batch.filter { $0.direction == direction }
                if !recs.isEmpty {
                    result += recs
                    filledDirections.insert(direction)
                }
            }
            if filledDirections.count == 3 { break }
        }
        return result
    }
    /// The single AI PICK shown for the visible (possibly mixed) set,
    /// recomputed from scores with the spec's tie-breaking.
    private var displayedPickId: UUID? {
        DiagnosisScoreCalculator.selectAIPick(from: currentBatch.map {
            DiagnosisScoreCalculator.ScoredCandidate(id: $0.designId, result: DiagnosisResult(
                total: $0.totalScore, harmony: $0.harmonyScore, size: $0.sizeScore,
                materialColor: $0.materialColorScore, impression: $0.impressionScore))
        })
    }
    private var favoriteDesignIds: Set<UUID> {
        Set(collectionItems.filter { $0.category == "お気に入り" }.map(\.designId))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if metrics == nil {
                    Label("顔分析がないため、提案を生成できません。先に顔写真のセットアップと分析を行ってください。",
                          systemImage: "person.crop.rectangle.badge.plus").font(.footnote)
                    NavigationLink("顔写真をセットアップする") { FaceSetupView() }
                } else if currentBatch.isEmpty {
                    Button("AI STYLIST の6案を生成する") { regenerateAll() }
                        .buttonStyle(.borderedProminent)
                } else {
                    ForEach([RecommendationDirection.bestMatch, .yourStyle, .balanced], id: \.self) { direction in
                        section(for: direction)
                    }
                }
                if let notice { Text(notice).font(.caption).foregroundStyle(.secondary) }
            }
            .padding(16)
        }
        .navigationTitle("AI STYLIST の提案")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { showHistory = true } label: { Label("履歴", systemImage: "clock.arrow.circlepath") }
                    .disabled(batches.count <= 1 && currentBatch.isEmpty)
                Button("一括再生成") { regenerateAll() }
                    .disabled(metrics == nil)
            }
        }
        .sheet(isPresented: $showHistory) {
            NavigationStack { RecommendationHistoryView() }
        }
        .sheet(item: $studioDesign) { design in
            NavigationStack { TryOnStudioView(design: design) }
        }
        .onChange(of: currentBatch.map(\.designId)) { _, _ in renderPreviews() }
        .task { renderPreviews() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("AI STYLIST", systemImage: "sparkles").font(.headline)
            if DiagnosisScoreCalculator.isLowConfidence(confidence), metrics != nil {
                Text("分析の信頼度が低め（\(Int(confidence * 100))%）のため、おすすめは「参考おすすめ（低信頼度）」と表示されます。")
                    .font(.caption).foregroundStyle(.orange)
            }
            Text("3つの方向性 × 2案。形状・リム構造・素材・色の組み合わせが重ならないよう分散させています。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func section(for direction: RecommendationDirection) -> some View {
        let recs = currentBatch.filter { $0.direction == direction.rawValue }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(directionTitle(direction)).font(.headline)
                Spacer()
                Button("この方向だけ再生成") { regenerate(direction: direction) }
                    .font(.footnote)
                    .disabled(metrics == nil)
            }
            Text(directionSubtitle(direction)).font(.caption).foregroundStyle(.secondary)
            ForEach(recs) { rec in
                if let design = designs.first(where: { $0.id == rec.designId }) {
                    proposalCard(rec: rec, design: design)
                }
            }
        }
    }

    private func proposalCard(rec: AIRecommendation, design: EyewearDesign) -> some View {
        let isFavorite = favoriteDesignIds.contains(design.id)
        return VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                Group {
                    if let preview = previews[design.id] {
                        Image(uiImage: preview).resizable().scaledToFill()
                    } else {
                        Color(.secondarySystemBackground).overlay { ProgressView() }
                    }
                }
                .frame(height: 190).frame(maxWidth: .infinity).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10))
                if rec.designId == displayedPickId {
                    Text(DiagnosisScoreCalculator.aiPickLabel(confidenceScore: confidence))
                        .font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.accentColor).foregroundStyle(.white)
                        .clipShape(Capsule()).padding(8)
                }
            }
            HStack {
                Text(design.baseShapeValue.label).font(.subheadline.bold())
                Spacer()
                Text("総合 \(rec.totalScore)点").font(.subheadline.bold())
                Button {
                    toggleFavorite(design)
                } label: {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .foregroundStyle(isFavorite ? .red : .primary)
                }
                .accessibilityLabel(isFavorite ? "お気に入りから外す" : "お気に入りに登録")
            }
            HStack(spacing: 4) {
                tag(design.material); tag(design.rimType)
                Circle().fill(Color(uiColor: UIColor(hex: design.colorHex))).frame(width: 12, height: 12)
                    .overlay(Circle().stroke(Color.secondary.opacity(0.4)))
            }
            Text(rec.stylistComment).font(.footnote).foregroundStyle(.secondary)
            HStack {
                if let metrics {
                    NavigationLink("診断を見る") {
                        DiagnosisDetailView(design: design, metrics: metrics, confidenceScore: confidence,
                                            desiredImpressions: desiredImpressions)
                    }
                    .font(.footnote)
                }
                Spacer()
                NavigationLink("改善案を見る") { ImprovementComparisonView(design: design) }
                    .font(.footnote)
                Button("比較に追加") {
                    notice = ComparisonManager.add(designId: design.id, in: context, existing: comparisonSets) == .added
                        ? "比較リストに追加しました（Compare Studioで見られます）" : "比較リストに追加できませんでした（満杯または追加済み）"
                }
                .font(.footnote)
                Button("詳細編集（Studio）") { studioDesign = design }
                    .font(.footnote.bold())
            }
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func tag(_ text: String) -> some View {
        Text(text).font(.caption2).padding(.horizontal, 6).padding(.vertical, 3)
            .background(Color(.tertiarySystemBackground)).clipShape(Capsule())
    }

    private func directionTitle(_ d: RecommendationDirection) -> String {
        switch d {
        case .bestMatch: return "BEST MATCH（顔に合う）"
        case .yourStyle: return "YOUR STYLE（印象に合う）"
        case .balanced: return "BALANCED（両立）"
        }
    }
    private func directionSubtitle(_ d: RecommendationDirection) -> String {
        switch d {
        case .bestMatch: return "顔との調和とサイズバランスを最優先"
        case .yourStyle: return "希望する印象との一致を最優先"
        case .balanced: return "調和と印象をバランスよく両立"
        }
    }

    // MARK: - Generation (insert-only; favourites and history are untouched)

    private func regenerateAll() {
        guard let metrics else { return }
        rotation += 1
        let proposals = AIRecommendationEngine.generateAll(metrics: metrics, desiredImpressions: desiredImpressions, rotation: rotation)
        let pick = AIRecommendationEngine.pickAIPick(in: proposals)
        RecommendationPersistence.recordBatch(proposals, aiPickId: pick, in: context)
        previews.removeAll()
        notice = "6案を新しく生成しました。過去の提案は履歴からいつでも見られます。お気に入り済みのデザインは変更されていません。"
    }

    private func regenerate(direction: RecommendationDirection) {
        guard let metrics else { return }
        rotation += 1
        // Kept sections' diversity keys are excluded, so the new pair cannot
        // duplicate a combination that stays on screen.
        let keptKeys = Set(currentBatch.filter { $0.direction != direction.rawValue }.compactMap { rec -> String? in
            guard let design = designs.first(where: { $0.id == rec.designId }) else { return nil }
            return "\(design.baseShape)|\(design.rimType)|\(design.material)|\(design.colorHex)"
        })
        let keptDirections = [RecommendationDirection.bestMatch, .yourStyle, .balanced].filter { $0 != direction }
        var proposals = AIRecommendationEngine.generate(direction: direction, metrics: metrics,
                                                        desiredImpressions: desiredImpressions,
                                                        excludingKeys: keptKeys, rotation: rotation)
        // Re-run AI PICK across the NEW full set (kept 4 + new 2) so exactly one pick exists per set.
        // Kept proposals are re-scored from their stored recommendations.
        var scored = proposals.map { DiagnosisScoreCalculator.ScoredCandidate(id: $0.design.id, result: $0.result) }
        for rec in currentBatch where rec.direction != direction.rawValue {
            scored.append(.init(id: rec.designId, result: DiagnosisResult(
                total: rec.totalScore, harmony: rec.harmonyScore, size: rec.sizeScore,
                materialColor: rec.materialColorScore, impression: rec.impressionScore)))
        }
        _ = keptDirections
        let pick = DiagnosisScoreCalculator.selectAIPick(from: scored)
        // The visible pick is recomputed at display time (displayedPickId),
        // so a mixed set after partial regeneration still shows exactly one.
        if let pick, proposals.contains(where: { $0.design.id == pick }) {
            RecommendationPersistence.recordBatch(proposals, aiPickId: pick, in: context)
        } else {
            RecommendationPersistence.recordBatch(proposals, aiPickId: nil, in: context)
            notice = "この方向の2案を再生成しました。AI PICK は保持中の案が引き続き対象です（履歴に記録されます）。"
            return
        }
        previews.removeAll()
        notice = "この方向の2案だけを再生成しました。他の方向の案と、お気に入り済みのデザインはそのままです。"
    }

    private func toggleFavorite(_ design: EyewearDesign) {
        if let item = collectionItems.first(where: { $0.designId == design.id && $0.category == "お気に入り" }) {
            context.delete(item)
        } else {
            context.insert(CollectionItem(designId: design.id, title: design.name, category: "お気に入り"))
        }
        try? context.save()
    }

    private func renderPreviews() {
        for rec in currentBatch {
            guard previews[rec.designId] == nil,
                  let design = designs.first(where: { $0.id == rec.designId }) else { continue }
            previews[rec.designId] = engine.render(baseImage: faceImage, metrics: metrics, design: design)
        }
    }
}

/// Proposal history: every batch ever generated, newest first.
/// Past proposals can be sent back to the Studio for re-editing, or to the
/// improvement screen (which doubles as the comparison entry until Phase 5).
struct RecommendationHistoryView: View {
    @Query(sort: \AIRecommendation.createdAt, order: .reverse) private var recommendations: [AIRecommendation]
    @Query private var designs: [EyewearDesign]
    @State private var studioDesign: EyewearDesign?

    var body: some View {
        List {
            ForEach(Array(RecommendationPersistence.batches(from: recommendations).enumerated()), id: \.offset) { _, batch in
                Section(batch.first.map { $0.createdAt.formatted(date: .abbreviated, time: .shortened) } ?? "") {
                    ForEach(batch) { rec in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(rec.direction).font(.caption.bold())
                                    if rec.isAIPick { Text("AI PICK").font(.caption2.bold()).foregroundStyle(Color.accentColor) }
                                    Text("総合 \(rec.totalScore)点").font(.caption)
                                }
                                Text(rec.stylistComment).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                            Spacer()
                            if let design = designs.first(where: { $0.id == rec.designId }) {
                                Menu {
                                    Button("再編集（Studio）") { studioDesign = design }
                                    NavigationLink("改善案・比較へ") { ImprovementComparisonView(design: design) }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                }
                            }
                        }
                    }
                }
            }
            if recommendations.isEmpty {
                Text("履歴はまだありません").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("提案履歴")
        .sheet(item: $studioDesign) { design in
            NavigationStack { TryOnStudioView(design: design) }
        }
    }
}
