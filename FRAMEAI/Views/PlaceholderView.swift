import SwiftUI

/// Placeholder for Phase 2-5 screens, so tab navigation is verifiable in Phase 1.
struct PlaceholderView: View {
    let title: String
    let phase: String
    let systemImage: String
    let summary: String

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: systemImage).font(.system(size: 44)).foregroundStyle(.secondary)
                Text(title).font(.title3.bold())
                Text("\(phase)で実装予定").font(.subheadline).foregroundStyle(.secondary)
                Text(summary).font(.footnote).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).padding(.horizontal, 32)
                Label("AI STYLIST", systemImage: "sparkles")
                    .font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color(.secondarySystemBackground)).clipShape(Capsule())
            }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        }
    }
}
