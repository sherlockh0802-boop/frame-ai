import SwiftUI
import SwiftData

/// Style Gallery (Phase 2, fully implemented).
/// - Header: current face photo status / setup entry / analysis buttons
/// - Filters: base shape, material, favourites only
/// - 2-column grid: 2D bezier preview (via TryOnRenderingProtocol, swappable
///   for the Phase 3 SceneKit renderer), name / material / colour tags,
///   favourite (heart) and "edit in Try-On Studio" buttons.
/// Favourites are stored as CollectionItem(category: "お気に入り") — the
/// Phase 1 schema has no favourite flag, and this reuses it without migration.
/// With no face photo, previews render on the sample silhouette.
struct StyleGalleryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \EyewearDesign.name) private var designs: [EyewearDesign]
    @Query(sort: \FacePhotoSet.capturedAt, order: .reverse) private var photoSets: [FacePhotoSet]
    @Query private var analyses: [FaceAnalysis]
    @Query private var collectionItems: [CollectionItem]
    @Query private var comparisonSets: [ComparisonSet]
    @Query private var profiles: [UserProfile]
    @State private var compareNotice: String?

    @State private var shapeFilter: BaseShape?
    @State private var materialFilter: EyewearMaterial?
    @State private var favoritesOnly = false
    @State private var showFaceSetup = false
    @State private var tryOnDesign: EyewearDesign?
    @State private var previews: [UUID: UIImage] = [:]

    /// The renderer is injected through the protocol so Phase 3 swaps one line.
    private let renderer: any TryOnRenderingProtocol = BezierTryOnRenderer()

    private var frontPhotoSet: FacePhotoSet? { photoSets.first(where: { $0.angleType == "front" }) ?? photoSets.first }
    private var currentAnalysis: FaceAnalysis? {
        guard let set = frontPhotoSet else { return nil }
        return analyses.first(where: { $0.photoSetId == set.id })
    }
    private var faceImage: UIImage? {
        frontPhotoSet.flatMap { LocalPhotoStore.load(relativePath: $0.localImagePath) }
    }
    private var favoriteDesignIds: Set<UUID> {
        Set(collectionItems.filter { $0.category == "お気に入り" }.map(\.designId))
    }
    private var filteredDesigns: [EyewearDesign] {
        designs.filter { design in
            (shapeFilter == nil || design.baseShapeValue == shapeFilter) &&
            (materialFilter == nil || design.materialValue == materialFilter) &&
            (!favoritesOnly || favoriteDesignIds.contains(design.id))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    filters
                    grid
                }
                .padding(16)
            }
            .navigationTitle("Style Gallery")
            .sheet(isPresented: $showFaceSetup) {
                NavigationStack { FaceSetupView() }
            }
            .sheet(item: $tryOnDesign) { design in
                NavigationStack { TryOnStudioView(design: design) }
            }
            .task {
                EyewearSeedData.seedIfNeeded(in: context, existing: designs)
                regeneratePreviews()
            }
            .onChange(of: filteredDesigns.map(\.id)) { _, _ in regeneratePreviews() }
            .onChange(of: frontPhotoSet?.id) { _, _ in previews.removeAll(); regeneratePreviews() }
        }
    }

    // MARK: - Header

    private var header: some View {
        StudioTheme.card {
            HStack(spacing: 14) {
                if let faceImage {
                    Image(uiImage: faceImage).resizable().scaledToFill()
                        .frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("顔写真：設定済み").font(.subheadline.bold())
                        if let analysis = currentAnalysis {
                            Text("信頼度 \(Int(analysis.confidenceScore * 100))% ・ 品質 \(frontPhotoSet.map { Int($0.qualityScore * 100) } ?? 0)点")
                                .font(.caption).foregroundStyle(.secondary)
                            NavigationLink("分析結果を見る") {
                                FaceAnalysisDetailView(analysis: analysis, image: faceImage)
                            }
                            .font(.footnote)
                            NavigationLink("AI STYLIST の提案（6案）を見る") {
                                AIRecommendationListView()
                            }
                            .font(.footnote)
                        } else {
                            Text("分析結果がありません").font(.caption).foregroundStyle(.secondary)
                        }
                        Button("写真を変更する") { showFaceSetup = true }.font(.footnote)
                    }
                } else {
                    Image(systemName: "person.crop.rectangle.badge.plus")
                        .font(.title2).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("顔写真が未設定です").font(.subheadline.bold())
                        Text("写真がなくても、サンプルシルエットでギャラリーを閲覧できます。")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("顔写真をセットアップする") { showFaceSetup = true }
                            .font(.footnote.bold())
                    }
                }
                Spacer()
            }
        }
    }

    // MARK: - Filters

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Menu {
                    Button("すべての形状") { shapeFilter = nil }
                    ForEach(BaseShape.allCases) { shape in
                        Button(shape.label) { shapeFilter = shape }
                    }
                } label: {
                    filterChip(title: shapeFilter?.label ?? "形状：すべて", active: shapeFilter != nil)
                }
                Menu {
                    Button("すべての素材") { materialFilter = nil }
                    ForEach(EyewearMaterial.allCases, id: \.self) { material in
                        Button(material.rawValue) { materialFilter = material }
                    }
                } label: {
                    filterChip(title: materialFilter?.rawValue ?? "素材：すべて", active: materialFilter != nil)
                }
                Toggle("お気に入りのみ", isOn: $favoritesOnly).toggleStyle(.button).font(.footnote)
            }
            Text("\(filteredDesigns.count)件の候補").font(.caption).foregroundStyle(.secondary)
            if let compareNotice { Text(compareNotice).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func filterChip(title: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Text(title).font(.footnote.bold())
            Image(systemName: "chevron.down").font(.caption2)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(active ? Color.accentColor.opacity(0.15) : Color(.secondarySystemBackground))
        .clipShape(Capsule())
    }

    // MARK: - Grid

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(filteredDesigns) { design in
                card(for: design)
            }
        }
    }

    private func card(for design: EyewearDesign) -> some View {
        let isFavorite = favoriteDesignIds.contains(design.id)
        return VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let preview = previews[design.id] {
                        Image(uiImage: preview).resizable().scaledToFill()
                    } else {
                        Color(.secondarySystemBackground)
                            .overlay { ProgressView() }
                    }
                }
                .frame(height: 150).frame(maxWidth: .infinity)
                .clipped().clipShape(RoundedRectangle(cornerRadius: 10))

                Button {
                    toggleFavorite(design)
                } label: {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .foregroundStyle(isFavorite ? .red : .primary)
                        .padding(7).background(.thinMaterial).clipShape(Circle())
                }
                .padding(6)
                .accessibilityLabel(isFavorite ? "お気に入りから外す" : "お気に入りに登録")
            }

            Text(design.baseShapeValue.label).font(.subheadline.bold())
            HStack(spacing: 4) {
                tag(design.materialValue.rawValue)
                Circle().fill(Color(uiColor: UIColor(hex: design.colorHex))).frame(width: 12, height: 12)
                    .overlay(Circle().stroke(Color.secondary.opacity(0.4)))
                if EyewearSeedData.isTemplate(design) { tag("テンプレート") }
                if let score = score(for: design) { tag("AI STYLIST \(score)点") }
            }
            Button {
                tryOnDesign = design
            } label: {
                Label("詳細編集（Try-On Studio）", systemImage: "slider.horizontal.3")
                    .font(.footnote.bold()).frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button {
                compareNotice = ComparisonManager.add(designId: design.id, in: context, existing: comparisonSets) == .added
                    ? "比較リストに追加しました" : "比較リストに追加できませんでした（満杯または追加済み）"
            } label: {
                Label("比較に追加", systemImage: "rectangle.split.2x1")
                    .font(.footnote).frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding(10)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func tag(_ text: String) -> some View {
        Text(text).font(.caption2).padding(.horizontal, 6).padding(.vertical, 3)
            .background(Color(.tertiarySystemBackground)).clipShape(Capsule())
    }

    // MARK: - Actions

    private func score(for design: EyewearDesign) -> Int? {
        guard let metrics = currentAnalysis?.metrics else { return nil }
        return DiagnosisScoreCalculator.calculate(
            metrics: metrics, design: design,
            desiredImpressions: profiles.first?.desiredImpressions ?? []).total
    }

    private func toggleFavorite(_ design: EyewearDesign) {
        if let item = collectionItems.first(where: { $0.designId == design.id && $0.category == "お気に入り" }) {
            context.delete(item)
        } else {
            context.insert(CollectionItem(designId: design.id, title: design.name, category: "お気に入り"))
        }
        try? context.save()
    }

    private func regeneratePreviews() {
        let metrics = currentAnalysis?.metrics
        for design in filteredDesigns where previews[design.id] == nil {
            previews[design.id] = renderer.render(baseImage: faceImage, metrics: metrics, design: design)
        }
    }
}

/// (Removed in Phase 3: the gallery's edit button now opens TryOnStudioView
/// directly in a sheet, instead of the Phase 2 hand-off placeholder.)
