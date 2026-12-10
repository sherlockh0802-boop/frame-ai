import SwiftUI
import UIKit

/// Two try-on images side by side with FULLY synchronized view state:
/// both images share one scale and one offset, held in this view, so a pinch
/// or drag on either side moves both in real time. Both images are rendered
/// from the same photo, at the same size, by the same engine — only the
/// design differs. A full-screen mode reuses the same synchronized state.
struct SynchronizedComparisonImageView: View {
    let leftImage: UIImage?
    let rightImage: UIImage?
    let leftLabel: String
    let rightLabel: String

    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var showFullScreen = false

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                pane(image: leftImage, label: leftLabel)
                pane(image: rightImage, label: rightLabel)
            }
            .gesture(syncGesture)
            HStack {
                Text("両画像は倍率・位置が連動しています").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Button("全画面で見る") { showFullScreen = true }.font(.caption)
                Button("リセット") { scale = 1; offset = .zero }.font(.caption)
            }
        }
        .sheet(isPresented: $showFullScreen) {
            NavigationStack {
                HStack(spacing: 8) {
                    pane(image: leftImage, label: leftLabel)
                    pane(image: rightImage, label: rightLabel)
                }
                .gesture(syncGesture)
                .padding(12)
                .navigationTitle("比較（全画面）")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("閉じる") { showFullScreen = false }
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        Button("リセット") { scale = 1; offset = .zero }
                    }
                }
            }
        }
    }

    private func pane(image: UIImage?, label: String) -> some View {
        VStack(spacing: 4) {
            ZStack {
                Color(.secondarySystemBackground)
                if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                        .scaleEffect(scale)
                        .offset(offset)
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 240)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 12))
            Text(label).font(.caption.bold()).lineLimit(1)
        }
    }

    /// One gesture state for BOTH panes — synchronization is structural,
    /// not a matter of copying values between two viewers.
    private var syncGesture: some Gesture {
        SimultaneousGesture(
            MagnifyGesture()
                .onChanged { value in scale = min(max(value.magnification, 1), 4) }
                .onEnded { _ in if scale <= 1.02 { scale = 1; offset = .zero } },
            DragGesture()
                .onChanged { value in if scale > 1 { offset = value.translation } }
                .onEnded { _ in if scale <= 1 { offset = .zero } }
        )
    }
}
