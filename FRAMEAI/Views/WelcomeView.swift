import SwiftUI
import SwiftData

struct WelcomeView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]
    @Query private var consentRecords: [ConsentRecord]

    @State private var showImpressionsStep = false
    @State private var draftImpressions: [String] = []
    @AppStorage("frameAI.onboardingCompleted") private var onboardingCompleted = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Spacer()
                Image(systemName: "eyeglasses").font(.system(size: 56)).foregroundStyle(.primary)
                Text("FRAME AI").font(.largeTitle.bold())
                Text("顔との調和と「なりたい印象」から、\n似合うメガネを探索・試着するスタジオ。")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                Label("写真とデータは、まずこの端末の中だけに保存されます。", systemImage: "lock.shield")
                    .font(.footnote).foregroundStyle(.secondary)
                Spacer()
                Button {
                    startAsGuest()
                } label: {
                    Text("ゲストとしてすぐに始める")
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                Text("アカウント登録は不要です。クラウド同期とクラウドAI診断は初期状態でOFFです。")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .sheet(isPresented: $showImpressionsStep) {
                NavigationStack {
                    DesiredImpressionsStepView(selected: $draftImpressions) {
                        saveImpressions()
                    }
                }
            }
        }
    }

    private func startAsGuest() {
        if profiles.isEmpty {
            context.insert(UserProfile(isGuest: true))
        }
        ConsentService.ensureInitialRecord(in: context, existing: consentRecords)
        try? context.save()
        draftImpressions = profiles.first?.desiredImpressions ?? []
        showImpressionsStep = true
    }

    private func saveImpressions() {
        guard let profile = profiles.first else { return }
        profile.setDesiredImpressions(draftImpressions)
        try? context.save()
        onboardingCompleted = true  // RootView now routes to MainTabView
    }
}
