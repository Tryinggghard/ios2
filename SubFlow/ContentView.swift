import SwiftUI
import Translation

struct ContentView: View {
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var speech = SpeechRecognizer()
    @StateObject private var translator = Translator()

    @State private var showingSettings = false
    @State private var showingMedia = false
    @State private var canvasSize: CGSize = .zero

    private var displayTranslation: String {
        settings.source == settings.target ? "" : translator.output
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "#0A0E13"), Color(hex: "#131C26")],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                header
                previewCanvas
                transcriptCard
                Spacer(minLength: 0)
                bottomBar
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
        .sheet(isPresented: $showingSettings) {
            StyleSheet()
                .environmentObject(settings)
        }
        .fullScreenCover(isPresented: $showingMedia) {
            MediaPlayerScreen()
                .environmentObject(settings)
        }
        .translationTask(settings.translationConfiguration) { session in
            await translator.attach(session)
        }
        .onChange(of: speech.text) { _, value in
            guard settings.source != settings.target else { return }
            translator.translate(value)
        }
        .onChange(of: settings.source) { _, newValue in
            translator.reset()
            speech.changeLanguage(localeID: newValue.speechLocale)
        }
        .onChange(of: settings.target) { _, _ in
            translator.reset()
            if settings.source != settings.target, !speech.text.isEmpty {
                translator.translate(speech.text)
            }
        }
        .onDisappear { speech.stop() }
    }

    // MARK: - 顶部

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("浮字")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("实时语音字幕 · 中日韩英互译")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
            }
            Spacer()
            Button {
                showingMedia = true
                speech.stop()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "film")
                        .font(.system(size: 12, weight: .bold))
                    Text("本地视频")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(.white.opacity(0.08)))
            }
            .padding(.trailing, 6)

            Button {
                showingSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(.white.opacity(0.08)))
            }
        }
    }

    // MARK: - 预览画布

    private var previewCanvas: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: "#1B2A3A"), Color(hex: "#0E1720")],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))

                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(.white.opacity(0.06))

                SubtitleOverlay(original: currentOriginal,
                                translation: displayTranslation,
                                containerSize: geo.size)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(.white.opacity(0.07), lineWidth: 1)
            )
            .onAppear { canvasSize = geo.size }
            .onChange(of: geo.size) { _, newValue in canvasSize = newValue }
        }
        .frame(height: 250)
    }

    private var currentOriginal: String {
        speech.text.isEmpty ? speech.frozenText : speech.text
    }

    // MARK: - 文本区

    private var transcriptCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(speech.isRunning ? Color(hex: "#34D399") : Color(hex: "#64748B"))
                    .frame(width: 7, height: 7)
                Text(speech.isRunning ? "正在聆听 \(settings.source.title)" : "已停止")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
                if translator.isPreparing {
                    Text("语言包准备中…")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange.opacity(0.9))
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if !speech.frozenText.isEmpty {
                        Text(speech.frozenText)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.3))
                    }
                    Text(speech.text.isEmpty ? "点下面的按钮开始收音" : speech.text)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(speech.text.isEmpty ? 0.25 : 0.75))

                    if !displayTranslation.isEmpty {
                        Divider().overlay(.white.opacity(0.08))
                        Text(displayTranslation)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color(hex: "#7DD3FC"))
                    }

                    if let error = speech.errorMessage ?? translator.errorMessage {
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundStyle(.red.opacity(0.85))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2)
            }
        }
        .padding(14)
        .frame(height: 150, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.white.opacity(0.04))
        )
    }

    // MARK: - 底部控制

    private var bottomBar: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                languageMenu(for: .source, label: "识别")
                Button {
                    settings.swapLanguages()
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(.white.opacity(0.07)))
                }
                languageMenu(for: .target, label: "翻译")
            }

            micButton
        }
    }

    private func languageMenu(for slot: LanguageSlot, label: String) -> some View {
        let current = slot == .source ? settings.source : settings.target
        return Menu {
            ForEach(AppLanguage.allCases) { language in
                Button {
                    if slot == .source { settings.source = language } else { settings.target = language }
                } label: {
                    HStack {
                        Text(language.title)
                        if language == current {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.35))
                Text(current.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.white.opacity(0.06))
            )
        }
    }

    private var micButton: some View {
        Button {
            if speech.isRunning {
                speech.stop()
                translator.reset()
            } else {
                Task { await startListening() }
            }
        } label: {
            ZStack {
                Circle()
                    .fill(Color(hex: "#38BDF8").opacity(0.14 + Double(speech.level) * 0.3))
                    .frame(width: 78, height: 78)
                    .scaleEffect(speech.isRunning ? 1 + CGFloat(speech.level) * 0.25 : 1)
                    .animation(.easeOut(duration: 0.12), value: speech.level)

                Circle()
                    .fill(speech.isRunning ? Color(hex: "#EF4444") : Color(hex: "#38BDF8"))
                    .frame(width: 62, height: 62)

                Image(systemName: speech.isRunning ? "stop.fill" : "mic.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .buttonStyle(.plain)
    }

    private func startListening() async {
        translator.reset()
        let granted = await speech.requestPermissions()
        guard granted else { return }
        speech.start(localeID: settings.source.speechLocale,
                     onDevice: settings.onDeviceRecognition)
    }

    private enum LanguageSlot {
        case source, target
    }
}

#Preview {
    ContentView().environmentObject(SettingsStore())
}
