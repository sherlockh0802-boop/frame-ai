import SwiftUI
import SwiftData

struct SettingsPrivacyView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \UserProfile.createdAt) private var profiles: [UserProfile]
    @Query(sort: \ConsentRecord.updatedAt) private var consentRecords: [ConsentRecord]
    @Query private var photoSets: [FacePhotoSet]
    @Query private var analyses: [FaceAnalysis]
    @Query private var designs: [EyewearDesign]
    @Query private var recommendations: [AIRecommendation]
    @Query private var collectionItems: [CollectionItem]

    @State private var showImpressionsEditor = false
    @State private var draftImpressions: [String] = []

    private var profile: UserProfile? { profiles.first }
    private var currentConsent: ConsentRecord? { ConsentRecord.latest(from: consentRecords) }

    var body: some View {
        NavigationStack {
            Form {
                impressionsSection
                privacySection
                CloudSyncSettingsSection(syncConsent: consentBinding(isSync: true).wrappedValue) { newValue in
                    consentBinding(isSync: true).wrappedValue = newValue
                }
                accountSection
                cloudAISettingsSection
                dataManagementSection
                consentHistorySection
                limitationsSection
            }
            .navigationTitle("Settings & Privacy")
            .sheet(isPresented: $showImpressionsEditor) {
                NavigationStack {
                    DesiredImpressionsStepView(selected: $draftImpressions) {
                        if let profile { profile.setDesiredImpressions(draftImpressions); try? context.save() }
                    }
                }
            }
        }
    }

    // MARK: - Desired impressions
    private var impressionsSection: some View {
        Section("希望する印象（最大\(DesiredImpression.maxSelection)つ）") {
            if let profile, !profile.desiredImpressions.isEmpty {
                ForEach(profile.desiredImpressions, id: \.self) { Text($0) }
            } else {
                Text("未設定").foregroundStyle(.secondary)
            }
            Button("印象を編集する") {
                draftImpressions = profile?.desiredImpressions ?? []
                showImpressionsEditor = true
            }
            if let profile {
                Label(profile.isGuest ? "ゲストとして利用中" : "登録ユーザー", systemImage: "person.circle")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Privacy & consent (Phase 1: fully implemented)
    private var privacySection: some View {
        Section {
            Text("標準では、すべてのデータはこの端末の中だけに保存されます。クラウド同期は下の専用セクションでのみONにできます（確認ダイアログで対象・目的を確認してから記録されます）。OFFに戻しても、端末内に保存されたデータはそのまま維持されます。")
                .font(.footnote).foregroundStyle(.secondary)

            Toggle("クラウドAI高度診断", isOn: consentBinding(isSync: false))
            Text("ONにした場合に限り、高度な解説のために顔の比率とデザインパラメータがクラウドAIへ送信されます。顔写真そのものは送信されません。顔写真から人種・健康状態・性格などのセンシティブな属性を推定することもありません。初期状態はOFFで、送信はこの同意がある場合だけ行われます。")
                .font(.footnote).foregroundStyle(.secondary)
        } header: {
            Text("プライバシー・同意管理")
        } footer: {
            Text("2つの同意は別々に管理されます。片方をONにしても、もう片方は自動でONになりません。")
        }
    }

    /// Each toggle change appends a new ConsentRecord (history), preserving the other flag.
    private func consentBinding(isSync: Bool) -> Binding<Bool> {
        Binding(
            get: { guard let current = currentConsent else { return false }
                   return isSync ? current.cloudSyncConsent : current.cloudAIConsent },
            set: { newValue in
                let current = currentConsent
                let oldSync = current?.cloudSyncConsent ?? false
                let oldAI = current?.cloudAIConsent ?? false
                if isSync { guard newValue != oldSync else { return } }
                else { guard newValue != oldAI else { return } }
                ConsentService.recordChange(
                    in: context,
                    cloudSyncConsent: isSync ? newValue : oldSync,
                    cloudAIConsent: isSync ? oldAI : newValue)
            }
        )
    }

    // MARK: - Cloud AI settings (Phase 4: used only when cloudAIConsent is ON)
    @State private var cloudEndpoint: String = CloudAISettings.endpoint
    @State private var cloudAPIKey: String = CloudAISettings.apiKey
    @State private var cloudSettingsSaved = false

    private var cloudAISettingsSection: some View {
        Section {
            TextField("エンドポイントURL", text: $cloudEndpoint)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("APIキー（Keychainに保存）", text: $cloudAPIKey)
            Button("クラウドAI設定を保存") {
                CloudAISettings.endpoint = cloudEndpoint
                CloudAISettings.apiKey = cloudAPIKey
                cloudSettingsSaved = true
            }
            if cloudSettingsSaved {
                Text("保存しました").font(.caption).foregroundStyle(.secondary)
            }
            Text("「クラウドAI高度診断」の同意がOFFの間は、この設定があっても外部通信は一切行われません。送信されるのは顔の比率とデザインパラメータだけで、写真そのものは送信されません。APIキーは端末のKeychainに保存されます。")
                .font(.footnote).foregroundStyle(.secondary)
        } header: {
            Text("クラウドAI接続設定（任意）")
        }
    }

    // MARK: - Account linking (Phase 6)
    @State private var linkMessage: String?

    private var accountSection: some View {
        Section {
            if let profile = profiles.first {
                HStack {
                    Text("ステータス").font(.subheadline)
                    Spacer()
                    Text(profile.isGuest ? "ゲスト利用中" : "アカウント連携済み")
                        .font(.subheadline.bold())
                        .foregroundStyle(profile.isGuest ? Color.secondary : Color.green)
                }
                if profile.isGuest {
                    SignInWithAppleView { appleUserId in
                        linkAccount(profile: profile, appleUserId: appleUserId)
                    } onFailure: { _ in
                        linkMessage = "サインインが完了しませんでした。ゲストのまま利用できます。"
                    }
                    Text("連携しても、ゲスト期間中に蓄積したデータ（顔写真・分析・デザイン・コレクション・診断履歴・同意履歴）は1件も移動・上書きされません。連携はプロフィールへの紐づけのみで、件数を移行前後で検証します。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if let linkMessage { Text(linkMessage).font(.caption).foregroundStyle(.secondary) }
        } header: {
            Text("アカウント")
        }
    }

    private func linkAccount(profile: UserProfile, appleUserId: String) {
        let before = currentCounts()
        AccountMigrationService.applyLink(profile: profile, appleUserId: appleUserId)
        do {
            try AccountMigrationService.verify(before: before, after: currentCounts(), wasGuest: true)
            try? context.save()
            linkMessage = "アカウント連携が完了しました。データ件数も移行前後で一致しています。"
        } catch {
            // Roll back the in-memory change; nothing was saved.
            profile.isGuest = true
            profile.accountId = ""
            linkMessage = "移行検証に失敗したため中断しました。データは変更されていません。"
        }
    }

    private func currentCounts() -> DataCounts {
        DataCounts(profiles: profiles.count, photoSets: photoSets.count, analyses: analyses.count,
                   designs: designs.count, recommendations: recommendations.count,
                   collectionItems: collectionItems.count, consentRecords: consentRecords.count)
    }

    private var dataManagementSection: some View {
        Section {
            NavigationLink("データ管理・削除（顔写真の個別削除／全データ消去）") {
                DataManagementView()
            }
        } header: {
            Text("データ管理")
        }
    }

    private var consentHistorySection: some View {
        Section("同意の履歴") {
            if consentRecords.isEmpty {
                Text("履歴はまだありません").foregroundStyle(.secondary)
            } else {
                ForEach(consentRecords.sorted(by: { $0.updatedAt > $1.updatedAt })) { record in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.updatedAt, format: .dateTime.year().month().day().hour().minute())
                            .font(.footnote.bold())
                        Text("クラウド同期: \(record.cloudSyncConsent ? "ON" : "OFF") ／ クラウドAI: \(record.cloudAIConsent ? "ON" : "OFF") ／ 同意バージョン \(record.consentVersion)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Limitations / disclaimer
    private var limitationsSection: some View {
        Section("ご利用にあたって") {
            Label("写真1枚だけでは、実際の掛け心地・重量感・UVカット性能は確定できません。これらは実物での確認が必要です。", systemImage: "info.circle")
                .font(.footnote)
            Label("AI STYLIST の提案は見た目の調和をもとにした参考情報で、視力や目の健康に関する診断ではありません。", systemImage: "eye")
                .font(.footnote)
            Label("顔の測定結果は写真の明るさ・角度によって誤差が出ます。再撮影で結果が変わることがあります。", systemImage: "camera")
                .font(.footnote)
        }
    }
}
