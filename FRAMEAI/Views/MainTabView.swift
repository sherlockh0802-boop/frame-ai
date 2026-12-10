import SwiftUI
import SwiftData

struct MainTabView: View {
    var body: some View {
        TabView {
            StyleGalleryView()
                .tabItem { Label("Style Gallery", systemImage: "square.grid.2x2") }

            TryOnTabView()
                .tabItem { Label("Try-On Studio", systemImage: "camera.viewfinder") }

            CompareStudioView()
                .tabItem { Label("Compare Studio", systemImage: "rectangle.split.2x1") }

            MyCollectionView()
                .tabItem { Label("My Collection", systemImage: "heart.text.square") }

            SettingsPrivacyView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
    }
}

struct RootView: View {
    @Query private var profiles: [UserProfile]
    // The profile is created at "guest start", before the impressions step finishes,
    // so routing must key on onboarding completion — not on profile existence alone.
    // Otherwise creating the profile would instantly swap Welcome away and lose the sheet.
    @AppStorage("frameAI.onboardingCompleted") private var onboardingCompleted = false

    @Environment(\.modelContext) private var context
    @Query private var consentRecords: [ConsentRecord]
    @Query private var designs: [EyewearDesign]

    var body: some View {
        Group {
            if profiles.isEmpty || !onboardingCompleted {
                WelcomeView()
            } else {
                MainTabView()
            }
        }
        .task {
            // First-launch bootstrap: initial consent record (both flags
            // false) and the 8 seed templates exist from the start.
            // The guest UserProfile itself is created by the Welcome
            // "guest start" action, so onboarding routing stays intact.
            ConsentService.ensureInitialRecord(in: context, existing: consentRecords)
            EyewearSeedData.seedIfNeeded(in: context, existing: designs)
        }
    }
}
