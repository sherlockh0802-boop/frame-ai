import SwiftUI
import SwiftData
import PhotosUI

/// UIImagePickerController wrapper for camera capture.
struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(parent: CameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

/// Face photo setup: import from the photo library or camera, store the file
/// locally, run on-device analysis, and persist FacePhotoSet + FaceAnalysis.
/// Existing sets are managed as a LIST so future angles (left45 / profile)
/// can be added without changing this screen's structure.
struct FaceSetupView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \FacePhotoSet.capturedAt, order: .reverse) private var photoSets: [FacePhotoSet]
    @Query private var analyses: [FaceAnalysis]

    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var pendingImage: UIImage?
    @State private var isAnalyzing = false
    @State private var statusMessage: String?
    @State private var lastWarnings: [String] = []

    var body: some View {
        List {
            Section("正面の顔写真を取り込む") {
                PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                    Label("写真ライブラリから選ぶ", systemImage: "photo.on.rectangle.angled")
                }
                Button {
                    showCamera = true
                } label: {
                    Label("カメラで撮影する", systemImage: "camera")
                }
                Text("写真はこの端末の中だけに保存され、外部サーバーへは送信されません。分析も端末内で行われます。")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            if let pendingImage {
                Section("取り込んだ写真") {
                    Image(uiImage: pendingImage).resizable().scaledToFit()
                        .frame(maxHeight: 260).frame(maxWidth: .infinity)
                    if isAnalyzing {
                        HStack { ProgressView(); Text("端末内で分析中…") }
                    } else {
                        Button("この写真を保存して分析する") {
                            Task { await saveAndAnalyze(pendingImage) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }

            if let statusMessage {
                Section {
                    Label(statusMessage, systemImage: "info.circle").font(.footnote)
                    ForEach(lastWarnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle").font(.footnote)
                    }
                }
            }

            Section("保存済みの顔写真（\(photoSets.count)件）") {
                if photoSets.isEmpty {
                    Text("まだありません").foregroundStyle(.secondary)
                }
                ForEach(photoSets) { set in
                    HStack(spacing: 12) {
                        if let image = LocalPhotoStore.load(relativePath: set.localImagePath) {
                            Image(uiImage: image).resizable().scaledToFill()
                                .frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(set.angleType == "front" ? "正面" : set.angleType).font(.subheadline.bold())
                            Text("品質 \(Int(set.qualityScore * 100))点 ・ \(set.isQualityPassed ? "品質OK" : "要再撮影の可能性")")
                                .font(.caption).foregroundStyle(.secondary)
                            Text(set.capturedAt, format: .dateTime.month().day().hour().minute())
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if let analysis = analyses.first(where: { $0.photoSetId == set.id }) {
                            NavigationLink("分析結果") {
                                FaceAnalysisDetailView(analysis: analysis,
                                                       image: LocalPhotoStore.load(relativePath: set.localImagePath))
                            }
                            .font(.footnote)
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) { delete(set) } label: { Label("削除", systemImage: "trash") }
                    }
                }
            }
        }
        .navigationTitle("顔写真セットアップ")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCamera) {
            CameraPicker { image in pendingImage = image }
        }
        .onChange(of: pickerItem) { _, newItem in
            Task {
                if let data = try? await newItem?.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    pendingImage = image
                }
            }
        }
    }

    private func saveAndAnalyze(_ image: UIImage) async {
        isAnalyzing = true
        defer { isAnalyzing = false }
        do {
            let relativePath = try LocalPhotoStore.save(image)
            let output = try await OnDeviceFaceAnalyzer.analyze(image: image)
            let photoSet = FacePhotoSet(angleType: "front", localImagePath: relativePath,
                                        qualityScore: output.qualityScore,
                                        isQualityPassed: output.isQualityPassed)
            context.insert(photoSet)
            let analysis = FaceAnalysis(photoSetId: photoSet.id, phase2Ratios: output.ratios,
                                        landmarks: output.landmarks,
                                        confidenceScore: output.confidenceScore,
                                        analysisVersion: OnDeviceFaceAnalyzer.analysisVersion)
            context.insert(analysis)
            try context.save()
            statusMessage = "保存と分析が完了しました（信頼度 \(Int(output.confidenceScore * 100))%）。"
            lastWarnings = output.warnings
            pendingImage = nil
        } catch {
            statusMessage = error.localizedDescription
            lastWarnings = []
        }
    }

    private func delete(_ set: FacePhotoSet) {
        for analysis in analyses where analysis.photoSetId == set.id { context.delete(analysis) }
        LocalPhotoStore.delete(relativePath: set.localImagePath)
        context.delete(set)
        try? context.save()
    }
}
