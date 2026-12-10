import SwiftUI
import UIKit
import SwiftData

/// Try-On Studio (Phase 3).
/// Edits a DETACHED working copy of the source design — the gallery template
/// or saved design that was handed in is never mutated. Saving inserts a new
/// design and a CollectionItem.
struct TryOnStudioView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \FacePhotoSet.capturedAt, order: .reverse) private var photoSets: [FacePhotoSet]
    @Query private var analyses: [FaceAnalysis]
    @Query private var profiles: [UserProfile]
    @Query private var comparisonSets: [ComparisonSet]

    private let sourceName: String
    @State private var working: EyewearDesign
    @State private var initialSnapshot: EyewearDesignSnapshot
    @State private var history = DesignHistoryManager()
    @State private var revision = 0

    @State private var rendered: UIImage?
    @State private var originalRendered: UIImage?
    @State private var compareHeld = false
    @State private var zoomScale: CGFloat = 1
    @State private var zoomOffset: CGSize = .zero
    @State private var section: StudioSection = .front
    @State private var fallbackNote: String?
    @State private var savedMessage: String?

    private let engine = SceneKitTryOnEngine()

    init(design: EyewearDesign) {
        sourceName = design.name
        let snapshot = EyewearDesignSnapshot(design)
        _working = State(initialValue: snapshot.makeDesign())
        _initialSnapshot = State(initialValue: snapshot)
    }

    enum StudioSection: String, CaseIterable, Identifiable {
        case front = "フロント", bridge = "ブリッジ", temple = "テンプル", endpiece = "ヨロイ",
             nosePad = "鼻パッド", hinge = "丁番", rimDetail = "リム細部", material = "素材・色", lens = "レンズ"
        var id: String { rawValue }
    }

    private var frontPhotoSet: FacePhotoSet? { photoSets.first(where: { $0.angleType == "front" }) ?? photoSets.first }
    private var faceImage: UIImage? { frontPhotoSet.flatMap { LocalPhotoStore.load(relativePath: $0.localImagePath) } }
    private var currentAnalysis: FaceAnalysis? {
        guard let set = frontPhotoSet else { return nil }
        return analyses.first(where: { $0.photoSetId == set.id })
    }
    private var metrics: FaceMetrics? { currentAnalysis?.metrics }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                previewArea
                presetRow
                sectionPicker
                panel
                if let fallbackNote {
                    Label(fallbackNote, systemImage: "wand.and.stars")
                        .font(.caption).foregroundStyle(.orange)
                }
                if let savedMessage {
                    Label(savedMessage, systemImage: "checkmark.circle").font(.footnote)
                }
            }
            .padding(16)
        }
        .navigationTitle("Try-On Studio")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(!history.canUndo)
                    .accessibilityLabel("元に戻す（Undo）")
                Button { redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .disabled(!history.canRedo)
                    .accessibilityLabel("やり直す（Redo）")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { saveToCollection() } label: { Label("保存", systemImage: "square.and.arrow.down") }
                NavigationLink {
                    DiagnosisDetailView(design: working, metrics: metrics,
                                        confidenceScore: currentAnalysis?.confidenceScore ?? 0,
                                        desiredImpressions: profiles.first?.desiredImpressions ?? [])
                } label: { Label("AI診断", systemImage: "sparkles") }
                NavigationLink {
                    ImprovementComparisonView(design: working)
                } label: { Label("改善案", systemImage: "wand.and.stars") }
                Button { addWorkingToComparison() } label: { Label("比較", systemImage: "rectangle.split.2x1") }
            }
        }
        .task(id: revision) { await renderAll() }
    }

    // MARK: - Preview

    private var previewArea: some View {
        VStack(spacing: 8) {
            if frontPhotoSet == nil {
                // Phase 6 edge case: zero face photos. The studio still works on
                // the sample silhouette, but guide the user to Face Setup.
                VStack(spacing: 6) {
                    Label("顔写真が未設定です", systemImage: "person.crop.rectangle.badge.plus")
                        .font(.subheadline.bold())
                    Text("現在はサンプルシルエットでプレビューしています。あなたの顔で試着するには顔写真のセットアップが必要です。")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    NavigationLink("顔写真をセットアップする") { FaceSetupView() }
                        .font(.footnote.bold())
                }
                .frame(maxWidth: .infinity)
                .padding(10)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            ZStack {
                if let image = compareHeld ? (originalRendered ?? rendered) : rendered {
                    Image(uiImage: image).resizable().scaledToFit()
                        .scaleEffect(zoomScale)
                        .offset(zoomOffset)
                        .gesture(zoomGesture)
                        .clipped()
                } else {
                    ProgressView().frame(height: 280)
                }
                if compareHeld {
                    Text("編集前").font(.caption.bold())
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(.thinMaterial).clipShape(Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(8)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 320)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            HStack {
                Text(compareHeld ? "編集前の状態を表示中" : "長押しで編集前と比較できます")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("リセット") { zoomScale = 1; zoomOffset = .zero }.font(.caption)
            }
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 0.25, pressing: { pressing in
                compareHeld = pressing
            }, perform: {})
            Text("比較ボタン：押している間、編集前が表示されます")
                .font(.caption2).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var zoomGesture: some Gesture {
        SimultaneousGesture(
            MagnifyGesture()
                .onChanged { value in zoomScale = min(max(value.magnification, 1), 4) }
                .onEnded { _ in if zoomScale <= 1.02 { zoomScale = 1; zoomOffset = .zero } },
            DragGesture()
                .onChanged { value in if zoomScale > 1 { zoomOffset = value.translation } }
                .onEnded { _ in if zoomScale <= 1 { zoomOffset = .zero } }
        )
    }

    private func renderAll() async {
        let design = working
        let image = faceImage, m = metrics
        rendered = engine.render(baseImage: image, metrics: m, design: design)
        if originalRendered == nil {
            originalRendered = engine.render(baseImage: image, metrics: m, design: initialSnapshot.makeDesign())
        }
    }

    // MARK: - Presets (editing-protected)

    private var presetRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("プリセット（指定外の部位は保持されます）").font(.subheadline.bold())
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(DesignPreset.all) { preset in
                        Button(preset.label) {
                            edit { preset.apply(to: $0) }
                        }
                        .buttonStyle(.bordered)
                        .accessibilityHint(preset.summary + "。変更範囲：" + preset.touches.joined(separator: "、"))
                    }
                }
            }
        }
    }

    // MARK: - Section panels

    private var sectionPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(StudioSection.allCases) { s in
                    Button(s.rawValue) { section = s }
                        .buttonStyle(.bordered)
                        .tint(section == s ? .accentColor : .secondary)
                        .font(.footnote.bold())
                }
            }
        }
    }

    @ViewBuilder
    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch section {
            case .front: frontPanel
            case .bridge: bridgePanel
            case .temple: templePanel
            case .endpiece: endpiecePanel
            case .nosePad: nosePadPanel
            case .hinge: hingePanel
            case .rimDetail: rimDetailPanel
            case .material: materialPanel
            case .lens: lensPanel
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var frontPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            pickerRow("ベース形状", options: enumBinding(\.baseShape, BaseShape.allCases.map(\.rawValue), labels: BaseShape.allCases.map(\.label)))
            pickerRow("リム構造", options: enumBinding(\.rimType, RimType.allCases.map(\.rawValue),
                                                         labels: ["フルリム", "ハーフリム（ナイロール）", "リムレス", "逆ナイロール（アンダーリム）"]))
            pickerRow("リムの太さ", options: enumBinding(\.rimThickness, RimThickness.allCases.map(\.rawValue),
                                                           labels: ["細型", "標準", "太型", "極太型"]))
            sliderRow("フロント幅の調整 (mm)", value: partSlider(\.frontPartData, get: { $0.frontPart.widthAdjustment },
                                                                set: { $0.frontPart.widthAdjustment = $1 }), range: -6...6, step: 0.5)
            sliderRow("縦幅の調整 (mm)", value: partSlider(\.frontPartData, get: { $0.frontPart.heightAdjustment },
                                                          set: { $0.frontPart.heightAdjustment = $1 }), range: -4...4, step: 0.5)
            sliderRow("傾斜角 (°)", value: partSlider(\.frontPartData, get: { $0.frontPart.tiltAngle },
                                                      set: { $0.frontPart.tiltAngle = $1 }), range: -10...10, step: 1)
            pickerRow("形状の微調整", options: partEnumBinding(get: { $0.frontPart.shapeAdjustment },
                                                                set: { var p = $0.frontPart; p.shapeAdjustment = $1; $0.frontPart = p },
                                                                values: ["standard", "lifted", "lowered"], labels: ["標準", "持ち上げ", "下げ"]))
        }
    }

    private var bridgePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            pickerRow("ブリッジ形状", options: partEnumBinding(get: { $0.bridgePart.shape },
                                                                 set: { var p = $0.bridgePart; p.shape = $1; $0.bridgePart = p },
                                                                 values: ["standard", "keyhole", "saddle"], labels: ["標準", "キーホール", "サドル"]))
            sliderRow("ブリッジ幅 (mm)", value: partSlider(\.bridgePartData, get: { $0.bridgePart.width },
                                                           set: { $0.bridgePart.width = $1 }), range: 14...24, step: 0.5)
            sliderRow("ブリッジ高さ (mm)", value: partSlider(\.bridgePartData, get: { $0.bridgePart.height },
                                                             set: { $0.bridgePart.height = $1 }), range: -3...3, step: 0.5)
        }
    }

    private var templePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            pickerRow("テンプルの太さ", options: partEnumBinding(get: { $0.templePart.thickness },
                                                                   set: { var p = $0.templePart; p.thickness = $1; $0.templePart = p },
                                                                   values: ["thin", "standard", "thick"], labels: ["細い", "標準", "太い"]))
            pickerRow("デザイン", options: partEnumBinding(get: { $0.templePart.design },
                                                             set: { var p = $0.templePart; p.design = $1; $0.templePart = p },
                                                             values: ["standard", "slim", "wide", "carved"], labels: ["標準", "スリム", "ワイド", "彫り風"]))
            sliderRow("テンプル長 (mm)", value: partSlider(\.templePartData, get: { $0.templePart.length },
                                                           set: { $0.templePart.length = $1 }), range: 130...160, step: 1)
            Text("奥行き方向の傾斜はフロントの傾斜角に連動します。").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var endpiecePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            pickerRow("ヨロイのデザイン", options: partEnumBinding(get: { $0.endpiecePart.design },
                                                                     set: { var p = $0.endpiecePart; p.design = $1; $0.endpiecePart = p },
                                                                     values: ["standard", "angular", "rounded"], labels: ["標準", "角ばった", "丸み"]))
            pickerRow("装飾", options: partEnumBinding(get: { $0.endpiecePart.decoration },
                                                         set: { var p = $0.endpiecePart; p.decoration = $1; $0.endpiecePart = p },
                                                         values: ["none", "rivet", "logo", "engraving"], labels: ["なし", "リベット", "ロゴ", "彫刻"]))
            sliderRow("ボリューム (mm)", value: partSlider(\.endpiecePartData, get: { $0.endpiecePart.width },
                                                           set: { $0.endpiecePart.width = $1 }), range: -2...4, step: 0.5)
        }
    }

    private var nosePadPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            pickerRow("鼻パッドの種類", options: partEnumBinding(get: { $0.nosePadPart.type },
                                                                   set: { var p = $0.nosePadPart; p.type = $1; $0.nosePadPart = p },
                                                                   values: ["integrated", "adjustable", "silicone", "metal"],
                                                                   labels: ["一体型", "クリングス（調整式）", "シリコン", "メタル"]))
            pickerRow("サイズ", options: partEnumBinding(get: { $0.nosePadPart.size },
                                                           set: { var p = $0.nosePadPart; p.size = $1; $0.nosePadPart = p },
                                                           values: ["small", "standard", "large"], labels: ["小", "標準", "大"]))
            colorRow("パッドの色", hex: Binding(
                get: { working.nosePadPart.colorHex },
                set: { newHex in edit { var p = $0.nosePadPart; p.colorHex = newHex; $0.nosePadPart = p } }))
        }
    }

    private var hingePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            pickerRow("丁番の仕様", options: partEnumBinding(get: { $0.hingePart.specification },
                                                               set: { var p = $0.hingePart; p.specification = $1; $0.hingePart = p },
                                                               values: ["standard", "spring", "barrel5", "barrel7"],
                                                               labels: ["標準", "スプリング", "5枚蝶番", "7枚蝶番"]))
            Toggle("丁番を見せる（露出デザイン）", isOn: Binding(
                get: { working.hingePart.isExposed },
                set: { v in edit { var p = $0.hingePart; p.isExposed = v; $0.hingePart = p } }))
            colorRow("丁番のメタルカラー", hex: Binding(
                get: { working.hingePart.colorHex },
                set: { newHex in edit { var p = $0.hingePart; p.colorHex = newHex; $0.hingePart = p } }))
        }
    }

    private var rimDetailPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            pickerRow("リム細部", options: partEnumBinding(get: { $0.rimDetailPart.detail },
                                                             set: { var p = $0.rimDetailPart; p.detail = $1; $0.rimDetailPart = p },
                                                             values: ["standard", "grooved", "bevelled"], labels: ["標準", "ミル打ち風（溝）", "ベベル"]))
            pickerRow("縁取り", options: partEnumBinding(get: { $0.rimDetailPart.edging },
                                                           set: { var p = $0.rimDetailPart; p.edging = $1; $0.rimDetailPart = p },
                                                           values: ["none", "metalLine", "colorLine"], labels: ["なし", "メタルライン", "カラーライン"]))
            colorRow("インナーリムの色", hex: Binding(
                get: { working.rimDetailPart.grooveColorHex ?? working.colorHex },
                set: { newHex in edit { var p = $0.rimDetailPart; p.grooveColorHex = newHex; $0.rimDetailPart = p } }))
        }
    }

    private var materialPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            pickerRow("素材", options: PickerOptions(
                binding: Binding(get: { working.material },
                                 set: { newMaterial in changeMaterial(newMaterial) }),
                values: EyewearMaterial.allCases.map(\.rawValue),
                labels: EyewearMaterial.allCases.map(\.rawValue)))
            finishPicker
            colorRow("フレームカラー", hex: Binding(
                get: { working.colorHex },
                set: { newHex in edit { $0.colorHex = newHex } }),
                     presets: [("ブラック", "#1A1A1A"), ("ダークブラウン", "#3B2A20"), ("べっ甲色", "#5B3A29"),
                               ("クリアグレー", "#C9CDD2AA"), ("ゴールド", "#C9A227"), ("シルバー", "#C0C0C0"),
                               ("ネイビー", "#22304A"), ("ワイン", "#7A1F2B")])
            pickerRow("柄", options: enumBinding(\.pattern, EyewearPattern.allCases.map(\.rawValue),
                                                   labels: ["なし", "べっ甲", "マーブル", "ストライプ", "木目", "ツートン", "グラデーション"]))
            sliderRow("柄の濃さ", value: directSlider(get: { $0.patternIntensity }, set: { $0.patternIntensity = $1 }),
                      range: 0...1, step: 0.05)
        }
    }

    /// Finish picker with material x finish exclusion control:
    /// incompatible finishes are disabled with the reason shown; if the
    /// current finish becomes incompatible after a material change, it
    /// auto-falls back to the first compatible finish (with a note).
    private var finishPicker: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("仕上げ").font(.subheadline)
            Picker("仕上げ", selection: Binding(
                get: { working.finish },
                set: { newFinish in edit { $0.finish = newFinish } })) {
                ForEach(EyewearFinish.allCases) { finish in
                    let compatible = MaterialFinishValidator.isCompatible(material: working.materialValue, finish: finish)
                    Text(finish.rawValue + (compatible ? "" : "（不可）")).tag(finish.rawValue)
                }
            }
            .pickerStyle(.menu)
            ForEach(EyewearFinish.allCases) { finish in
                if !MaterialFinishValidator.isCompatible(material: working.materialValue, finish: finish),
                   case let .incompatible(_, _, reason) = incompatibleError(for: finish) {
                    Text("※ \(finish.rawValue)：\(reason)")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func incompatibleError(for finish: EyewearFinish) -> MaterialFinishValidationError? {
        do { try MaterialFinishValidator.validate(material: working.materialValue, finish: finish); return nil }
        catch let error as MaterialFinishValidationError { return error }
        catch { return nil }
    }

    private func changeMaterial(_ newMaterial: String) {
        edit { design in
            design.material = newMaterial
            if !MaterialFinishValidator.isCompatible(material: design.materialValue, finish: design.finishValue),
               let fallback = MaterialFinishValidator.compatibleFinishes(for: design.materialValue).first {
                design.finish = fallback.rawValue
                fallbackNote = "素材「\(newMaterial)」では前の仕上げが使えないため、「\(fallback.rawValue)」に自動で切り替えました。"
            }
        }
    }

    private var lensPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            pickerRow("レンズカラー", options: enumBinding(\.lensColor,
                                                             ["clear", "gray", "brown", "green", "blue", "pink", "yellow"],
                                                             labels: ["クリア", "グレー", "ブラウン", "グリーン", "ブルー", "ピンク", "イエロー"]))
            sliderRow("濃度（透明度）", value: directSlider(get: { $0.lensOpacity }, set: { $0.lensOpacity = $1 }),
                      range: 0...1, step: 0.05)
            Toggle("グラデーション", isOn: Binding(get: { working.lensGradient },
                                                   set: { v in edit { $0.lensGradient = v } }))
            Toggle("ミラー風反射", isOn: Binding(get: { working.lensMirror },
                                                 set: { v in edit { $0.lensMirror = v } }))
            Text("※見た目（外観）のシミュレーションであり、実際のUVカット率や防眩性能を示すものではありません")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: - Control builders

    private func pickerRow(_ title: String, options: PickerOptions) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            Picker(title, selection: options.binding) {
                ForEach(Array(options.values.enumerated()), id: \.offset) { index, value in
                    Text(options.labels[index]).tag(value)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
        }
    }

    /// A string binding plus the value/label lists its menu picker displays.
    struct PickerOptions {
        var binding: Binding<String>
        var values: [String]
        var labels: [String]
    }

    private func enumBinding(_ keyPath: ReferenceWritableKeyPath<EyewearDesign, String>,
                             _ values: [String], labels: [String]) -> PickerOptions {
        PickerOptions(
            binding: Binding(get: { working[keyPath: keyPath] },
                             set: { v in edit { $0[keyPath: keyPath] = v } }),
            values: values, labels: labels)
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(String(format: "%.1f", value.wrappedValue)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: step, onEditingChanged: { editing in
                if editing { history.checkpoint(EyewearDesignSnapshot(working)) }
                else { revision += 1 }
            })
        }
    }

    private func colorRow(_ title: String, hex: Binding<String>, presets: [(String, String)] = []) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                ColorPicker(title, selection: Binding(
                    get: { Color(uiColor: UIColor(hex: hex.wrappedValue)) },
                    set: { newColor in hex.wrappedValue = UIColor(newColor).hexStringRGBA }), supportsOpacity: true)
                    .labelsHidden()
            }
            if !presets.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(presets, id: \.1) { preset in
                            Button {
                                hex.wrappedValue = preset.1
                            } label: {
                                VStack(spacing: 2) {
                                    Circle().fill(Color(uiColor: UIColor(hex: preset.1)))
                                        .frame(width: 26, height: 26)
                                        .overlay(Circle().stroke(Color.secondary.opacity(0.4)))
                                    Text(preset.0).font(.caption2)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Binding factories
    // Discrete controls checkpoint BEFORE the change; sliders checkpoint on
    // drag start (see sliderRow). Every mutation writes ONLY its own field /
    // its own part struct, which is what guarantees part independence.

    private func edit(_ mutate: (EyewearDesign) -> Void) {
        history.checkpoint(EyewearDesignSnapshot(working))
        mutate(working)
        revision += 1
    }

    private func partEnumBinding(get: @escaping (EyewearDesign) -> String,
                                 set: @escaping (EyewearDesign, String) -> Void,
                                 values: [String], labels: [String]) -> PickerOptions {
        PickerOptions(
            binding: Binding(get: { get(working) }, set: { v in edit { set($0, v) } }),
            values: values, labels: labels)
    }

    private func partSlider(_ dataKeyPath: KeyPath<EyewearDesign, Data>,
                            get: @escaping (EyewearDesign) -> Double,
                            set: @escaping (EyewearDesign, Double) -> Void) -> Binding<Double> {
        _ = dataKeyPath
        return Binding(get: { get(working) }, set: { v in set(working, v); revision += 0 })
    }

    private func directSlider(get: @escaping (EyewearDesign) -> Double,
                              set: @escaping (EyewearDesign, Double) -> Void) -> Binding<Double> {
        Binding(get: { get(working) }, set: { v in set(working, v) })
    }

    // MARK: - Undo / Redo / Save

    private func undo() {
        if let snapshot = history.undo(current: EyewearDesignSnapshot(working)) {
            snapshot.apply(to: working)
            revision += 1
        }
    }

    private func redo() {
        if let snapshot = history.redo(current: EyewearDesignSnapshot(working)) {
            snapshot.apply(to: working)
            revision += 1
        }
    }

    private func saveToCollection() {
        let copy = EyewearDesignSnapshot(working).makeDesign()
        copy.name = working.name.hasSuffix("カスタム") ? working.name : working.name + "（カスタム）"
        context.insert(copy)
        var renderPath = ""
        if let rendered, let path = try? LocalPhotoStore.save(rendered) { renderPath = path }
        // Complete save (Phase 5): scores + stylist commentary at save time are
        // stored with the item, alongside the render image and the design
        // (which carries all 7 parts and lens settings). Without a face
        // analysis the scores stay 0 and the UI shows "未診断" honestly.
        var scores: DiagnosisResult?
        var comment = ""
        if let metrics {
            let result = DiagnosisScoreCalculator.evaluate(metrics: metrics, design: copy,
                                                           desiredImpressions: profiles.first?.desiredImpressions ?? [])
            scores = result
            comment = LocalStylistEngine.commentary(metrics: metrics, design: copy, result: result,
                                                    desiredImpressions: profiles.first?.desiredImpressions ?? [])
        }
        context.insert(CollectionItem(designId: copy.id, title: copy.name, category: "普段使い",
                                      memo: "\(sourceName) から編集", renderImagePath: renderPath,
                                      scoreTotal: scores?.total ?? 0, scoreHarmony: scores?.harmony ?? 0,
                                      scoreSize: scores?.size ?? 0, scoreMaterialColor: scores?.materialColor ?? 0,
                                      scoreImpression: scores?.impression ?? 0, stylistComment: comment))
        try? context.save()
        savedMessage = "コレクションに保存しました（\(copy.name)）。"
    }

    private func addWorkingToComparison() {
        // The comparison list references saved designs; the working copy is
        // saved as a design first (without a collection item) so Compare
        // Studio can load it with all 7 parts intact.
        let copy = EyewearDesignSnapshot(working).makeDesign()
        context.insert(copy)
        try? context.save()
        let result = ComparisonManager.add(designId: copy.id, in: context, existing: comparisonSets)
        savedMessage = result == .added ? "比較リストに追加しました（Compare Studioで見られます）。"
            : result == .alreadyPresent ? "すでに比較リストにあります。" : "比較リストが満杯（最大4案）です。"
    }
}

extension UIColor {
    /// "#RRGGBBAA" — the 8-digit form EyewearDesign color fields use when alpha matters.
    var hexStringRGBA: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X%02X",
                      Int((r * 255).rounded()), Int((g * 255).rounded()),
                      Int((b * 255).rounded()), Int((a * 255).rounded()))
    }
}
