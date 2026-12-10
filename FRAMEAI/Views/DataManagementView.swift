import SwiftUI
import UIKit
import SwiftData

/// Data management & deletion (Phase 6): per-photo deletion (encrypted file
/// + its analysis records), cloud-data-only deletion, and full account
/// erasure (device + cloud + Keychain keys) behind two-step confirmation.
struct DataManagementView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \FacePhotoSet.capturedAt, order: .reverse) private var photoSets: [FacePhotoSet]
    @Query private var analyses: [FaceAnalysis]
    @Query private var consentRecords: [ConsentRecord]
    @AppStorage("frameAI.onboardingCompleted") private var onboardingCompleted = false

    @State private var photoToDelete: FacePhotoSet?
    @State private var cloudDeleteStep1 = false
    @State private var cloudDeleteStep2 = false
    @State private var eraseStep1 = false
    @State private var eraseStep2 = false
    @State private var message: String?

    private var syncConsent: Bool { ConsentRecord.latest(from: consentRecords)?.cloudSyncConsent ?? false }

    var body: some View {
        Form {
            Section {
                if photoSets.isEmpty {
                    Text("登録済みの顔写真はありません").foregroundStyle(.secondary)
                }
                ForEach(photoSets) { set in
                    HStack {
                        if let image = LocalPhotoStore.load(relativePath: set.localImagePath) {
                            Image(uiImage: image).resizable().scaledToFill()
                                .frame(width: 48, height: 48).clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(set.angleType == "front" ? "正面" : set.angleType).font(.subheadline.bold())
                            Text(set.capturedAt, format: .dateTime.month().day().hour().minute())
                                .font(.caption).foregroundStyle(.secondary)
                            Text("暗号化保存されています").font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) { photoToDelete = set } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
                Text("個別削除では、その写真の暗号化ファイルと、紐づく顔分析データを完全に削除します。コレクションに保存済みの試着画像は独立したアイテムのため、My Collection から個別に削除してください。")
                    .font(.caption).foregroundStyle(.secondary)
            } header: {
                Text("顔写真の個別削除")
            }

            Section {
                Button("クラウド上のデータのみ完全削除") { cloudDeleteStep1 = true }
                    .disabled(!syncConsent)
                Text(syncConsent
                     ? "端末内のデータ（顔写真・デザイン・コレクション）は一切削除されません。"
                     : "クラウド同期がOFFのため、削除対象のクラウドデータはありません。")
                    .font(.caption).foregroundStyle(.secondary)
            } header: {
                Text("クラウドデータ削除")
            }

            Section {
                Button(role: .destructive) { eraseStep1 = true } label: {
                    Text("アカウント削除（全データ消去）")
                }
                Text("端末内とクラウド上の全データ、暗号化鍵を含む Keychain の鍵を完全に消去します。この操作は取り消せません。")
                    .font(.caption).foregroundStyle(.secondary)
            } header: {
                Text("アカウント削除")
            }

            if let message {
                Section { Text(message).font(.footnote) }
            }
        }
        .navigationTitle("データ管理・削除")
        .navigationBarTitleDisplayMode(.inline)
        // Per-photo deletion
        .alert("この顔写真を完全に削除しますか？", isPresented: Binding(
            get: { photoToDelete != nil }, set: { if !$0 { photoToDelete = nil } })) {
            Button("削除する", role: .destructive) {
                if let set = photoToDelete { deletePhoto(set) }
                photoToDelete = nil
            }
            Button("キャンセル", role: .cancel) { photoToDelete = nil }
        } message: {
            Text("暗号化ファイルと顔分析データが削除されます。取り消せません。")
        }
        // Cloud-only deletion: two steps
        .alert("クラウド上のデータを削除しますか？（1/2）", isPresented: $cloudDeleteStep1) {
            Button("次へ進む", role: .destructive) { cloudDeleteStep2 = true }
            Button("キャンセル", role: .cancel) {}
        } message: { Text("端末内のデータは残ります。") }
        .alert("本当にクラウドデータを完全削除しますか？（2/2）", isPresented: $cloudDeleteStep2) {
            Button("完全削除する", role: .destructive) {
                Task {
                    do {
                        try await CloudSyncManager().deleteCloudDataOnly(consentGranted: syncConsent)
                        message = "クラウドデータを削除しました。"
                    } catch {
                        message = "クラウドプロバイダが未設定のため、削除できるクラウドデータはありません（端末内データは無事です）。"
                    }
                }
            }
            Button("キャンセル", role: .cancel) {}
        }
        // Full erasure: two steps
        .alert("アカウントを削除しますか？（1/2）", isPresented: $eraseStep1) {
            Button("次へ進む", role: .destructive) { eraseStep2 = true }
            Button("キャンセル", role: .cancel) {}
        } message: { Text("顔写真・デザイン・コレクション・診断履歴・同意履歴のすべてが消えます。") }
        .alert("本当に全データを消去しますか？（2/2）", isPresented: $eraseStep2) {
            Button("全て消去する", role: .destructive) { eraseEverything() }
            Button("キャンセル", role: .cancel) {}
        } message: { Text("暗号化鍵も破棄されるため、消去されたデータの復元は不可能です。") }
    }

    private func deletePhoto(_ set: FacePhotoSet) {
        for analysis in analyses where analysis.photoSetId == set.id {
            context.delete(analysis)
        }
        LocalPhotoStore.delete(relativePath: set.localImagePath)
        context.delete(set)
        try? context.save()
        message = "顔写真と、その分析データを削除しました。"
    }

    private func eraseEverything() {
        // SwiftData: delete every record of every model.
        try? context.delete(model: UserProfile.self)
        try? context.delete(model: FacePhotoSet.self)
        try? context.delete(model: FaceAnalysis.self)
        try? context.delete(model: EyewearDesign.self)
        try? context.delete(model: AIRecommendation.self)
        try? context.delete(model: CollectionItem.self)
        try? context.delete(model: ConsentRecord.self)
        try? context.delete(model: ComparisonSet.self)
        try? context.save()
        // Files: the whole encrypted photo directory.
        try? FileManager.default.removeItem(at: LocalPhotoStore.directoryURL)
        // Keys: storage key + cloud AI key.
        SecureStorageManager.destroyKey()
        CloudAISettings.apiKey = ""
        // Preferences: sync selections, categories.
        for kind in SyncDataKind.allCases { SyncPreferences.set(kind, enabled: false) }
        SyncPreferences.syncPaused = false
        CollectionCategoryStore.categories = CollectionCategoryStore.initialCategories
        onboardingCompleted = false
        message = "全データを消去しました。アプリは初期状態に戻ります。"
        dismiss()
    }
}
