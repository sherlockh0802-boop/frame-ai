import SwiftUI
import UIKit
import SwiftData

/// Detail & editing sheet for one collection item: title / memo / category
/// editing, the full saved spec (all 7 parts + lens), the saved AI scores and
/// stylist comment, duplicate, delete (with confirmation), and hand-offs to
/// the Studio and Compare Studio. The 7-part spec is read from the linked
/// EyewearDesign, which is the single source of truth for parameters.
struct CollectionDetailSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allItems: [CollectionItem]
    @Query private var comparisonSets: [ComparisonSet]

    let item: CollectionItem
    let design: EyewearDesign?

    @State private var title: String
    @State private var memo: String
    @State private var category: String
    @State private var showDeleteConfirmation = false
    @State private var showStudio = false
    @State private var notice: String?

    init(item: CollectionItem, design: EyewearDesign?) {
        self.item = item
        self.design = design
        _title = State(initialValue: item.title)
        _memo = State(initialValue: item.memo)
        _category = State(initialValue: item.category)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("タイトル・メモ・カテゴリー") {
                    TextField("タイトル", text: $title)
                    TextField("メモ", text: $memo, axis: .vertical).lineLimit(3...6)
                    Picker("カテゴリー", selection: $category) {
                        ForEach(CollectionCategoryStore.categories, id: \.self) { Text($0).tag($0) }
                    }
                    Button("変更を保存") {
                        item.title = title
                        item.memo = memo
                        item.category = category
                        try? context.save()
                        notice = "保存しました"
                    }
                    if let notice { Text(notice).font(.caption).foregroundStyle(.secondary) }
                }

                if item.hasScores {
                    Section("保存時のAI診断") {
                        scoreRow("総合", item.scoreTotal)
                        scoreRow("顔との調和", item.scoreHarmony)
                        scoreRow("サイズバランス", item.scoreSize)
                        scoreRow("カラー・素材", item.scoreMaterialColor)
                        scoreRow("希望印象との一致", item.scoreImpression)
                        if !item.stylistComment.isEmpty {
                            Text(item.stylistComment).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Section("保存時のAI診断") {
                        Text("このアイテムは診断なしで保存されています（未診断）。").font(.footnote).foregroundStyle(.secondary)
                    }
                }

                if let design {
                    Section("保存時のスペック（7部位）") {
                        specRow("基本形状", design.baseShapeValue.label)
                        specRow("リム構造・太さ", "\(design.rimType) / \(design.rimThickness)")
                        specRow("素材・仕上げ", "\(design.material) / \(design.finish)")
                        specRow("カラー・柄", "\(design.colorHex) / \(design.pattern)（濃さ \(String(format: "%.2f", design.patternIntensity))）")
                        specRow("1. フロント", "幅調整 \(design.frontPart.widthAdjustment) mm / 縦 \(design.frontPart.heightAdjustment) mm / 傾斜 \(design.frontPart.tiltAngle)° / \(design.frontPart.shapeAdjustment)")
                        specRow("2. ブリッジ", "\(design.bridgePart.shape) / 幅 \(design.bridgePart.width) mm / 高さ \(design.bridgePart.height) mm")
                        specRow("3. テンプル", "\(design.templePart.thickness) / \(design.templePart.design) / 長さ \(design.templePart.length) mm")
                        specRow("4. ヨロイ", "\(design.endpiecePart.design) / 装飾 \(design.endpiecePart.decoration) / ボリューム \(design.endpiecePart.width) mm")
                        specRow("5. 鼻パッド", "\(design.nosePadPart.type) / \(design.nosePadPart.size) / \(design.nosePadPart.colorHex)")
                        specRow("6. 丁番", "\(design.hingePart.specification) / \(design.hingePart.colorHex) / 露出 \(design.hingePart.isExposed ? "あり" : "なし")")
                        specRow("7. リム細部", "\(design.rimDetailPart.detail) / 縁取り \(design.rimDetailPart.edging)")
                        specRow("レンズ", "\(design.lensColor) / 濃度 \(Int(design.lensOpacity * 100))% / グラデーション \(design.lensGradient ? "あり" : "なし") / ミラー \(design.lensMirror ? "あり" : "なし")")
                        specRow("保存日時", item.savedAt.formatted(date: .abbreviated, time: .shortened))
                    }
                    Section {
                        Button("Try-On Studioで再編集する") { showStudio = true }
                        Button("Compare Studioへ送る") {
                            let result = ComparisonManager.add(designId: design.id, in: context, existing: comparisonSets)
                            notice = result == .added ? "比較リストに追加しました"
                                : result == .alreadyPresent ? "すでに比較リストにあります" : "比較リストが満杯（最大4案）です"
                        }
                        Button("複製する（コピー）") {
                            _ = CollectionOperations.duplicate(item: item, design: design, in: context)
                            notice = "複製しました（元のアイテムはそのままです）"
                        }
                    }
                }

                Section {
                    Button(role: .destructive) { showDeleteConfirmation = true } label: {
                        Label("このアイテムを削除", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("アイテム詳細")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("閉じる") { dismiss() } }
            }
            .alert("このアイテムを削除しますか？", isPresented: $showDeleteConfirmation) {
                Button("削除する", role: .destructive) {
                    CollectionOperations.delete(item: item, allItems: allItems, in: context)
                    dismiss()
                }
                Button("キャンセル", role: .cancel) {}
            } message: {
                Text("紐づく試着画像も削除されます。デザイン本体や他のアイテムには影響しません。この操作は取り消せません。")
            }
            .sheet(isPresented: $showStudio) {
                if let design {
                    NavigationStack { TryOnStudioView(design: design) }
                }
            }
        }
    }

    private func scoreRow(_ title: String, _ value: Int) -> some View {
        HStack { Text(title).font(.subheadline); Spacer(); Text("\(value)").bold().monospacedDigit() }
    }
    private func specRow(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption.bold()).foregroundStyle(.secondary)
            Text(value).font(.subheadline)
        }
    }
}
