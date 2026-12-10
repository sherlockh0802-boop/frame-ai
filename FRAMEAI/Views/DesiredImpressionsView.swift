import SwiftUI

/// Picker enforcing the max-3 rule in the UI: tapping a 4th item does not
/// silently fail or just disable — it surfaces an explicit limit message.
struct DesiredImpressionsPicker: View {
    @Binding var selected: [String]
    @State private var showLimitMessage = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("希望する印象").font(.headline)
                Spacer()
                Text("\(selected.count) / \(DesiredImpression.maxSelection)")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityLabel("選択中 \(selected.count)件、上限 \(DesiredImpression.maxSelection)件")
            }
            Text("最大\(DesiredImpression.maxSelection)つまで選べます。AI STYLIST はこの印象に寄せて提案します。")
                .font(.footnote).foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                ForEach(DesiredImpression.allCases) { impression in
                    let isSelected = selected.contains(impression.rawValue)
                    Button {
                        toggle(impression.rawValue, isSelected: isSelected)
                    } label: {
                        HStack {
                            Text(impression.rawValue).font(.subheadline)
                            Spacer()
                            if isSelected { Image(systemName: "checkmark.circle.fill") }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(isSelected ? Color.accentColor.opacity(0.15) : Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .stroke(isSelected ? Color.accentColor : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            if showLimitMessage {
                Label("選択できるのは最大\(DesiredImpression.maxSelection)つまでです。変更するには先に1つ外してください。",
                      systemImage: "exclamationmark.circle")
                    .font(.footnote).foregroundStyle(.orange)
            }
        }
    }

    private func toggle(_ label: String, isSelected: Bool) {
        if isSelected {
            selected.removeAll { $0 == label }; showLimitMessage = false
        } else if selected.count < DesiredImpression.maxSelection {
            selected.append(label); showLimitMessage = false
        } else {
            showLimitMessage = true
        }
    }
}

/// Onboarding step shown right after guest start, and reused from Settings.
struct DesiredImpressionsStepView: View {
    @Binding var selected: [String]
    var onDone: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            DesiredImpressionsPicker(selected: $selected).padding(20)
        }
        .navigationTitle("なりたい印象")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("完了") { onDone(); dismiss() }
            }
        }
    }
}
