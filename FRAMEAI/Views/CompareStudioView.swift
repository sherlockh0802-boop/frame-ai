import SwiftUI
import UIKit
import SwiftData

/// Compare Studio (Phase 5): up to 4 candidates, left slot pinned/first,
/// right slot paged through the rest, fully synchronized viewer, spec table,
/// and the AI STYLIST comparison card.
struct CompareStudioView: View {
    @Environment(\.modelContext) private var context
    @Query private var comparisonSets: [ComparisonSet]
    @Query private var designs: [EyewearDesign]
    @Query private var collectionItems: [CollectionItem]
    @Query(sort: \FacePhotoSet.capturedAt, order: .reverse) private var photoSets: [FacePhotoSet]
    @Query private var analyses: [FaceAnalysis]
    @Query private var profiles: [UserProfile]

    @State private var rightIndex = 0
    @State private var images: [UUID: UIImage] = [:]
    @State private var studioDesign: EyewearDesign?
    @State private var showCandidatePicker = false

    private let engine = SceneKitTryOnEngine()

    private var set: ComparisonSet? { comparisonSets.first }
    private var candidateDesigns: [EyewearDesign] {
        (set?.designIds ?? []).compactMap { id in designs.first(where: { $0.id == id }) }
    }
    private var leftDesign: EyewearDesign? {
        guard let set, let id = ComparisonLogic.leftDesignId(ids: set.designIds, pinned: set.pinnedDesignId) else { return nil }
        return designs.first(where: { $0.id == id })
    }
    private var rightDesigns: [EyewearDesign] {
        guard let set else { return [] }
        return ComparisonLogic.rightDesignIds(ids: set.designIds, pinned: set.pinnedDesignId)
            .compactMap { id in designs.first(where: { $0.id == id }) }
    }
    private var rightDesign: EyewearDesign? {
        guard !rightDesigns.isEmpty else { return nil }
        return rightDesigns[min(rightIndex, rightDesigns.count - 1)]
    }
    private var frontPhotoSet: FacePhotoSet? { photoSets.first(where: { $0.angleType == "front" }) ?? photoSets.first }
    private var faceImage: UIImage? { frontPhotoSet.flatMap { LocalPhotoStore.load(relativePath: $0.localImagePath) } }
    private var metrics: FaceMetrics? {
        guard let set = frontPhotoSet else { return nil }
        return analyses.first(where: { $0.photoSetId == set.id })?.metrics
    }
    private var favoriteIds: Set<UUID> { Set(collectionItems.filter { $0.category == "お気に入り" }.map(\.designId)) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    candidateManager
                    if let leftDesign, let rightDesign {
                        SynchronizedComparisonImageView(
                            leftImage: images[leftDesign.id], rightImage: images[rightDesign.id],
                            leftLabel: leftDesign.name, rightLabel: rightDesign.name)
                        if rightDesigns.count > 1 {
                            rightPager
                        }
                        specTable(left: leftDesign, right: rightDesign)
                        stylistCard(left: leftDesign, right: rightDesign)
                        actionRow(left: leftDesign, right: rightDesign)
                    } else if candidateDesigns.count == 1 {
                        Text("比較にはもう1案必要です。下の「候補を追加」から選んでください。")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Text("比較候補がまだありません。Style Gallery・AI提案・My Collection・Try-On Studio の各画面から「比較に追加」できます（最大4案）。")
                            .font(.footnote).foregroundStyle(.secondary)
                        if frontPhotoSet == nil {
                            Text("顔写真が未設定のため、プレビューはサンプルシルエットになります。")
                                .font(.footnote).foregroundStyle(.secondary)
                            NavigationLink("顔写真をセットアップする") { FaceSetupView() }
                                .font(.footnote.bold())
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("Compare Studio")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("候補を追加") { showCandidatePicker = true }
                        .disabled(candidateDesigns.count >= ComparisonSet.maxItems)
                }
            }
            .sheet(isPresented: $showCandidatePicker) { candidatePicker }
            .sheet(item: $studioDesign) { design in
                NavigationStack { TryOnStudioView(design: design) }
            }
            .task {
                _ = ComparisonManager.currentSet(in: context, existing: comparisonSets)
                renderImages()
            }
            .onChange(of: set?.designIds) { _, _ in renderImages() }
        }
    }

    // MARK: - Candidate management (swap / remove / reorder / pin)

    private var candidateManager: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("比較候補（\(candidateDesigns.count) / \(ComparisonSet.maxItems)案）").font(.subheadline.bold())
            ForEach(candidateDesigns) { design in
                HStack {
                    if set?.pinnedDesignId == design.id {
                        Image(systemName: "pin.fill").foregroundStyle(Color.accentColor)
                    }
                    Text(design.name).font(.footnote).lineLimit(1)
                    Spacer()
                    Button(set?.pinnedDesignId == design.id ? "ピンを外す" : "ピン留め") {
                        if let set { ComparisonManager.togglePin(designId: design.id, in: set, in: context) }
                    }
                    .font(.caption)
                    Button(role: .destructive) {
                        if let set { ComparisonManager.remove(designId: design.id, from: set, in: context) }
                    } label: { Image(systemName: "trash") }
                    .font(.caption)
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            if candidateDesigns.count > 1 {
                Text("並び順は下のリストで変更できます（左端が基準スロットの初期値です）。")
                    .font(.caption2).foregroundStyle(.secondary)
                List {
                    ForEach(candidateDesigns) { design in
                        Text(design.name).font(.footnote)
                    }
                    .onMove { source, destination in
                        if let set { ComparisonManager.reorder(set, from: source, to: destination, in: context) }
                    }
                }
                .listStyle(.plain)
                .frame(height: CGFloat(candidateDesigns.count) * 40)
                .environment(\.editMode, .constant(.active))
            }
        }
    }

    private var candidatePicker: some View {
        NavigationStack {
            List {
                ForEach(designs.filter { !candidateDesigns.contains($0) }) { design in
                    Button {
                        _ = ComparisonManager.add(designId: design.id, in: context, existing: comparisonSets)
                        showCandidatePicker = false
                    } label: {
                        HStack {
                            Text(design.name).font(.subheadline)
                            Spacer()
                            Text(design.baseShapeValue.label).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if designs.allSatisfy({ candidateDesigns.contains($0) }) {
                    Text("追加できるデザインがありません").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("比較候補を選ぶ")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Right slot pager

    private var rightPager: some View {
        VStack(spacing: 4) {
            TabView(selection: $rightIndex) {
                ForEach(Array(rightDesigns.enumerated()), id: \.element.id) { index, design in
                    VStack(spacing: 4) {
                        if let image = images[design.id] {
                            Image(uiImage: image).resizable().scaledToFit().frame(height: 150)
                        }
                        Text("右スロット候補 \(index + 1) / \(rightDesigns.count)：\(design.name)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .automatic))
            .frame(height: 190)
            Text("左右スワイプで右側の比較対象を切り替えられます。上の並列表示にも即座に反映されます。")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: - Spec table

    private func result(for design: EyewearDesign) -> DiagnosisResult? {
        metrics.map { DiagnosisScoreCalculator.evaluate(metrics: $0, design: design,
                                                        desiredImpressions: profiles.first?.desiredImpressions ?? []) }
    }

    private func specTable(left: EyewearDesign, right: EyewearDesign) -> some View {
        let rl = result(for: left), rr = result(for: right)
        return VStack(alignment: .leading, spacing: 0) {
            Text("スペック比較").font(.headline).padding(.bottom, 8)
            specRow("基本形状", left.baseShapeValue.label, right.baseShapeValue.label)
            specRow("リム構造", left.rimType, right.rimType)
            specRow("リムの太さ", left.rimThickness, right.rimThickness)
            specRow("素材", left.material, right.material)
            specRow("カラー / 仕上げ", "\(left.colorHex) / \(left.finish)", "\(right.colorHex) / \(right.finish)")
            specRow("柄", left.pattern, right.pattern)
            specRow("レンズ", "\(left.lensColor) \(Int(left.lensOpacity * 100))%", "\(right.lensColor) \(Int(right.lensOpacity * 100))%")
            if let rl, let rr {
                specRow("総合スコア", "\(rl.total)", "\(rr.total)", bold: true)
                specRow("顔との調和", "\(rl.harmony)", "\(rr.harmony)")
                specRow("サイズバランス", "\(rl.size)", "\(rr.size)")
                specRow("カラー・素材", "\(rl.materialColor)", "\(rr.materialColor)")
                specRow("希望印象との一致", "\(rl.impression)", "\(rr.impression)")
            } else {
                Text("顔分析がないためスコアは表示できません。").font(.caption).foregroundStyle(.secondary).padding(.top, 6)
            }
        }
    }

    @ViewBuilder
    private func specRow(_ title: String, _ leftValue: String, _ rightValue: String, bold: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(title).font(.caption.bold()).frame(width: 86, alignment: .leading)
            Text(leftValue).font(bold ? .caption.bold() : .caption).frame(maxWidth: .infinity, alignment: .leading)
            Text(rightValue).font(bold ? .caption.bold() : .caption).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        Divider()
    }

    // MARK: - AI STYLIST comparison card

    private func stylistCard(left: EyewearDesign, right: EyewearDesign) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("AI STYLIST の比較解説", systemImage: "sparkles").font(.headline)
            Text(ComparisonStylist.commentary(a: left, b: right,
                                              resultA: result(for: left), resultB: result(for: right),
                                              desiredImpressions: profiles.first?.desiredImpressions ?? []))
                .font(.subheadline)
            Text("この解説は端末内のロジックで生成されています（クラウドAI同意がOFFの場合、外部通信は行いません）。")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14).background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func actionRow(left: EyewearDesign, right: EyewearDesign) -> some View {
        HStack(spacing: 12) {
            ForEach([left, right], id: \.id) { design in
                VStack(spacing: 6) {
                    Button {
                        toggleFavorite(design)
                    } label: {
                        Label(favoriteIds.contains(design.id) ? "お気に入り済み" : "お気に入り登録",
                              systemImage: favoriteIds.contains(design.id) ? "heart.fill" : "heart")
                            .font(.caption.bold())
                    }
                    .buttonStyle(.bordered)
                    Button("Studioで再編集") { studioDesign = design }
                        .font(.caption.bold())
                        .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func toggleFavorite(_ design: EyewearDesign) {
        if let item = collectionItems.first(where: { $0.designId == design.id && $0.category == "お気に入り" }) {
            context.delete(item)
        } else {
            let r = result(for: design)
            context.insert(CollectionItem(designId: design.id, title: design.name, category: "お気に入り",
                                          scoreTotal: r?.total ?? 0, scoreHarmony: r?.harmony ?? 0,
                                          scoreSize: r?.size ?? 0, scoreMaterialColor: r?.materialColor ?? 0,
                                          scoreImpression: r?.impression ?? 0))
        }
        try? context.save()
    }

    private func renderImages() {
        for design in candidateDesigns where images[design.id] == nil {
            images[design.id] = engine.render(baseImage: faceImage, metrics: metrics, design: design)
        }
    }
}
