import SwiftUI
import SwiftData

/// Cloud sync controls (Phase 6) inside Settings & Privacy.
///
/// Turning sync ON is a two-step act: the confirmation dialog spells out
/// WHAT is synced, WHY, retention, and that it can be revoked at any time
/// with local data preserved — only after confirming is a ConsentRecord
/// written. Turning OFF never deletes local data; the user separately
/// chooses whether cloud-side data is deleted too.
struct CloudSyncSettingsSection: View {
    @Environment(\.modelContext) private var context
    let syncConsent: Bool
    let onConsentChange: (Bool) -> Void

    @State private var manager = CloudSyncManager()
    @State private var showEnableConfirm = false
    @State private var showDisableOptions = false
    @State private var kindSelection: [SyncDataKind: Bool] = [:]
    @State private var message: String?

    var body: some View {
        Section {
            if !syncConsent {
                Button("クラウド同期をONにする") { showEnableConfirm = true }
                Text("初期状態はOFFです。ONにする前に、同期対象と条件を確認します。")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                ForEach(SyncDataKind.allCases) { kind in
                    Toggle(isOn: binding(for: kind)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.rawValue).font(.subheadline)
                            if kind == .facePhotos {
                                Text("推奨はOFFです。顔写真は端末内のみに留めるのが最も安全です。")
                                    .font(.caption2).foregroundStyle(.orange)
                            }
                        }
                    }
                }
                Toggle("同期を一時停止", isOn: Binding(
                    get: { SyncPreferences.syncPaused },
                    set: { SyncPreferences.syncPaused = $0; manager.refreshStatus(consentGranted: syncConsent) }))
                HStack {
                    Text("状態").font(.subheadline)
                    Spacer()
                    Text(statusText).font(.subheadline).foregroundStyle(.secondary)
                }
                if let last = manager.lastSyncAt {
                    HStack {
                        Text("最終同期").font(.subheadline)
                        Spacer()
                        Text(last, format: .dateTime.month().day().hour().minute()).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Button(role: .destructive) { showDisableOptions = true } label: {
                    Text("クラウド同期を解除（OFF）")
                }
                Text("解除しても、iPhone端末内の顔写真・デザイン・コレクションは一切削除されません。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
        } header: {
            Text("クラウド同期（任意・初期OFF）")
        }
        .onAppear {
            manager.refreshStatus(consentGranted: syncConsent)
            for kind in SyncDataKind.allCases { kindSelection[kind] = SyncPreferences.isEnabled(kind) }
        }
        .alert("クラウド同期を有効にしますか？", isPresented: $showEnableConfirm) {
            Button("同意してONにする") { onConsentChange(true); manager.refreshStatus(consentGranted: true) }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("同期されるデータ：選択した項目（お気に入り・コレクション／診断履歴・設定／顔写真）だけです。目的：端末の故障・機種変更時の復元。保存期間：解除またはクラウドデータ削除を実行するまで。いつでも解除でき、解除後も端末内データは残ります。")
        }
        .confirmationDialog("クラウド同期を解除します", isPresented: $showDisableOptions, titleVisibility: .visible) {
            Button("解除する（クラウドデータは残す）") {
                onConsentChange(false)
                manager.refreshStatus(consentGranted: false)
                message = "同期を解除しました。端末内データはそのままです。"
            }
            Button("解除して、クラウドデータも削除する", role: .destructive) {
                Task {
                    try? await manager.deleteCloudDataOnly(consentGranted: syncConsent)
                    onConsentChange(false)
                    manager.refreshStatus(consentGranted: false)
                    message = "同期を解除し、クラウドデータの削除をリクエストしました。端末内データはそのままです。"
                }
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("どちらを選んでも、端末内のデータは削除されません。")
        }
    }

    private var statusText: String {
        switch manager.status {
        case .off: return "OFF"
        case .paused: return "一時停止中"
        case .ready(let name): return "有効（\(name)）"
        case .syncing: return "同期中…"
        case .failed(let text): return "エラー：\(text)"
        }
    }

    private func binding(for kind: SyncDataKind) -> Binding<Bool> {
        Binding(
            get: { kindSelection[kind] ?? SyncPreferences.isEnabled(kind) },
            set: { kindSelection[kind] = $0; SyncPreferences.set(kind, enabled: $0) })
    }
}
