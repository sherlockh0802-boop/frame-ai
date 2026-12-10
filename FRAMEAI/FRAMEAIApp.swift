import SwiftUI
import SwiftData

@main
struct FRAMEAIApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            UserProfile.self,
            FacePhotoSet.self,
            FaceAnalysis.self,
            EyewearDesign.self,
            AIRecommendation.self,
            CollectionItem.self,
            ConsentRecord.self,
            ComparisonSet.self
        ])
        // Privacy first: local storage only. CloudKit is intentionally NOT configured.
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false, cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(sharedModelContainer)
    }
}
