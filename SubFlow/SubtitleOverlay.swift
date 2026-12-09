import SwiftUI

/// 可拖动、可变字号/颜色/位置的字幕浮层
struct SubtitleOverlay: View {
    @EnvironmentObject private var settings: SettingsStore

    let original: String
    let translation: String
    let containerSize: CGSize

    @GestureState private var dragTranslation: CGSize = .zero
    @State private var startOffset: CGSize = .zero

    private var displayText: String {
        if settings.showOriginal, !original.isEmpty {
            return translation.isEmpty ? original : "\(original)\n\(translation)"
        }
        return translation.isEmpty ? original : translation
    }

    var body: some View {
        let offset = CGSize(width: settings.offsetX + dragTranslation.width,
                            height: settings.offsetY + dragTranslation.height)

        VStack(spacing: 0) {
            Text(displayText.isEmpty ? "字幕预览" : displayText)
                .font(.system(size: settings.fontSize,
                              weight: settings.boldText ? .bold : .regular,
                              design: .rounded))
                .foregroundStyle(settings.textColor)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .shadow(color: .black.opacity(0.8), radius: 3, x: 0, y: 1)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.black.opacity(settings.backgroundOpacity))
                )
                .opacity(displayText.isEmpty ? 0.35 : 1)
                .frame(maxWidth: containerSize.width - 24)
        }
        .offset(offset)
        .gesture(
            DragGesture()
                .updating($dragTranslation) { value, state, _ in
                    state = value.translation
                }
                .onEnded { value in
                    settings.offsetX += value.translation.width
                    settings.offsetY += value.translation.height
                    clampOffset()
                }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func clampOffset() {
        let maxX = max(0, containerSize.width / 2 - 60)
        let maxY = max(0, containerSize.height / 2 - 30)
        settings.offsetX = min(max(settings.offsetX, -maxX), maxX)
        settings.offsetY = min(max(settings.offsetY, -maxY), maxY)
    }
}
