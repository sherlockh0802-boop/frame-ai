import SwiftUI
import UIKit
import SwiftData

/// My Collection (Phase 5): category chips (user-creatable), grid/list
/// toggle, sorting (saved date / score / manual drag order), and the detail
/// sheet for editing, duplicating and hand-offs.
struct MyCollectionView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CollectionItem.savedAt, order: .reverse) private var items: [CollectionItem]
    @Query private var designs: [EyewearDesign]

    @State private var categoryFilter: String = "すべて"
    @State private var sortMode: SortMode = .savedDate
    @State private var isGrid = true
    @State private var selectedItem: CollectionItem?
    @State private var showNewCategory = false
    @State private var newCategoryName = ""
    @State private var categoryToRename: String?
    @State private var renameText = ""
    @State private var categoryToDelete: String?
    @State private var categoriesVersion = 0  // bump to refresh chips after store edits

    enum SortMode: String, CaseIterable {
        case savedDate = "保存順", score = "スコア順", manual = "手動順"
    }

    private var categories: [String] {
        _ = categoriesVersion
        return ["すべて"] + CollectionCategoryStore.categories
    }

    private var filteredItems: [CollectionItem] {
        let filtered = categoryFilter == "すべて" ? items : items.filter { $0.category == categoryFilter }
        switch sortMode {
        case .savedDate: return filtered.sorted { $0.savedAt > $1.savedAt }
        case .score: return filtered.sorted { $0.scoreTotal > $1.scoreTotal }
        case .manual: return filtered.sorted { $0.sortOrder < $1.sortOrder }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                categoryChips
                sortAndLayoutRow
                if filteredItems.isEmpty {
                    ContentUnavailableView("アイテムがありません", systemImage: "heart.text.square",
                                           description: Text("お気に入りや保存したデザインがここに表示されます。"))
                        .frame(maxHeight: .infinity)
                } else if isGrid {
                    gridView
                } else {
                    listView
                }
            }
            .padding(.horizontal, 12)
            .navigationTitle("My Collection")
            .sheet(item: $selectedItem) { item in
                CollectionDetailSheet(item: item, design: designs.first(where: { $0.id == item.designId }))
            }
            .alert("新しいカテゴリー", isPresented: $showNewCategory) {
                TextField("カテゴリー名", text: $newCategoryName)
                Button("作成") {
                    if CollectionCategoryStore.add(newCategoryName) { categoriesVersion += 1 }
                    newCategoryName = ""
                }
                Button("キャンセル", role: .cancel) { newCategoryName = "" }
            }
            .alert("カテゴリー名を変更", isPresented: Binding(
                get: { categoryToRename != nil },
                set: { if !$0 { categoryToRename = nil } })) {
                TextField("新しい名前", text: $renameText)
                Button("変更") {
                    if let old = categoryToRename, CollectionCategoryStore.rename(old, to: renameText) {
                        // Items follow the rename — no orphaned categories.
                        for item in items where item.category == old { item.category = renameText }
                        try? context.save()
                        if categoryFilter == old { categoryFilter = renameText }
                        categoriesVersion += 1
                    }
                    categoryToRename = nil
                }
                Button("キャンセル", role: .cancel) { categoryToRename = nil }
            }
            .alert("カテゴリーを削除しますか？", isPresented: Binding(
                get: { categoryToDelete != nil },
                set: { if !$0 { categoryToDelete = nil } })) {
                Button("削除する", role: .destructive) {
                    if let target = categoryToDelete, CollectionCategoryStore.delete(target) {
                        for item in items where item.category == target {
                            item.category = CollectionCategoryStore.fallbackCategory
                        }
                        try? context.save()
                        if categoryFilter == target { categoryFilter = "すべて" }
                        categoriesVersion += 1
                    }
                    categoryToDelete = nil
                }
                Button("キャンセル", role: .cancel) { categoryToDelete = nil }
            } message: {
                Text("このカテゴリーのアイテムは「\(CollectionCategoryStore.fallbackCategory)」へ移動します。アイテム自体は削除されません。")
            }
        }
    }

    // MARK: - Category chips + management

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(categories, id: \.self) { category in
                    Button(category) { categoryFilter = category }
                        .buttonStyle(.bordered)
                        .tint(categoryFilter == category ? .accentColor : .secondary)
                        .font(.footnote.bold())
                        .contextMenu {
                            if category != "すべて" && !CollectionCategoryStore.protectedCategories.contains(category) {
                                Button("名称変更") { categoryToRename = category; renameText = category }
                                Button("削除", role: .destructive) { categoryToDelete = category }
                            }
                        }
                }
                Button {
                    showNewCategory = true
                } label: { Label("追加", systemImage: "plus") }
                    .buttonStyle(.bordered)
                    .font(.footnote.bold())
            }
        }
    }

    private var sortAndLayoutRow: some View {
        HStack {
            Picker("並び替え", selection: $sortMode) {
                ForEach(SortMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.menu)
            Text("\(filteredItems.count)件").font(.caption).foregroundStyle(.secondary)
            Spacer()
            if sortMode == .manual {
                Text("リスト表示でドラッグ並べ替えできます").font(.caption2).foregroundStyle(.secondary)
            }
            Button {
                isGrid.toggle()
            } label: {
                Image(systemName: isGrid ? "list.bullet" : "square.grid.2x2")
            }
            .accessibilityLabel(isGrid ? "リスト表示に切り替え" : "グリッド表示に切り替え")
        }
    }

    // MARK: - Grid

    private var gridView: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(filteredItems) { item in
                    itemCard(item)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func itemCard(_ item: CollectionItem) -> some View {
        let design = designs.first(where: { $0.id == item.designId })
        return VStack(alignment: .leading, spacing: 6) {
            Group {
                if !item.renderImagePath.isEmpty, let image = LocalPhotoStore.load(relativePath: item.renderImagePath) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let design {
                    // No saved render: draw a fresh one on the silhouette so the
                    // card never shows a broken placeholder.
                    Image(uiImage: BezierTryOnRenderer().render(baseImage: nil, metrics: nil, design: design))
                        .resizable().scaledToFill()
                } else {
                    Color(.secondarySystemBackground)
                }
            }
            .frame(height: 110).frame(maxWidth: .infinity).clipped()
            .clipShape(RoundedRectangle(cornerRadius: 10))

            Text(item.title).font(.subheadline.bold()).lineLimit(2)
            HStack(spacing: 4) {
                Text(item.category).font(.caption2)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Color(.tertiarySystemBackground)).clipShape(Capsule())
                if item.hasScores {
                    Text("\(item.scoreTotal)点").font(.caption2.bold())
                } else {
                    Text("未診断").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Text(item.savedAt, format: .dateTime.month().day())
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .contentShape(Rectangle())
        .onTapGesture { selectedItem = item }
    }

    // MARK: - List (supports manual drag reorder)

    private var listView: some View {
        List {
            ForEach(filteredItems) { item in
                Button { selectedItem = item } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(.subheadline.bold()).foregroundStyle(.primary)
                            Text("\(item.category) ・ \(item.savedAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if item.hasScores { Text("\(item.scoreTotal)点").font(.subheadline.bold()) }
                    }
                }
            }
            .onMove { source, destination in
                guard sortMode == .manual else { return }
                var ordered = filteredItems
                ordered.move(fromOffsets: source, toOffset: destination)
                for (index, item) in ordered.enumerated() { item.sortOrder = Double(index) }
                try? context.save()
            }
        }
        .listStyle(.plain)
        .environment(\.editMode, .constant(sortMode == .manual ? .active : .inactive))
    }
}
