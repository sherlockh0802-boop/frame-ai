import SwiftUI
import SwiftData

/// Try-On Studio tab: opens the studio with the most recently saved custom
/// design, or the first template. The gallery's edit button is the primary
/// entry point; this tab exists so the studio is reachable standalone too.
struct TryOnTabView: View {
    @Query(sort: \EyewearDesign.name) private var designs: [EyewearDesign]
    @Environment(\.modelContext) private var context

    var body: some View {
        if let design = designs.first(where: { !$0.name.hasSuffix(EyewearSeedData.templateSuffix) }) ?? designs.first {
            NavigationStack { TryOnStudioView(design: design) }
                .id(design.id)  // rebuild the studio when the target design changes
        } else {
            PlaceholderView(title: "Try-On Studio", phase: "Phase 3", systemImage: "camera.viewfinder",
                            summary: "テンプレートの読み込み中です。Style Gallery からも開けます。")
                .task { EyewearSeedData.seedIfNeeded(in: context, existing: designs) }
        }
    }
}
