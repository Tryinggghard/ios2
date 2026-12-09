import SwiftUI
import AVFoundation
import AVKit
import Translation
import UniformTypeIdentifiers

struct MediaPlayerScreen: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var media = MediaPlayerRecognizer()

    @State private var showingImporter = false
    @State private var isPlaying = false
    @State private var progress: Double = 0
    @State private var duration: Double = 1

    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private var displayTranslation: String {
        settings.source == settings.target ? "" : media.text.isEmpty ? "" : media.text
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 12) {
                topBar
                videoArea
                subtitleReadout
                controls
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
        .translationTask(settings.translationConfiguration) { session in
            await translatorBridge.attach(session)
        }
        .fileImporter(isPresented: $showingImporter,
                      allowedContentTypes: [.movie, .audio, .video],
                      allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .onReceive(ticker) { _ in
            updateProgress()
        }
        .onDisappear {
            media.stop()
        }
    }

    // 用一个轻量桥把翻译结果接进来
    @StateObject private var translatorBridge = MediaTranslationBridge()

    // MARK: - 顶部

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(.white.opacity(0.1)))
            }

            Text(media.fileName.isEmpty ? "本地视频字幕" : media.fileName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)

            Spacer()

            languageChip(for: .source)
            Button {
                settings.swapLanguages()
                translatorBridge.reset()
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.6))
            }
            languageChip(for: .target)
        }
        .padding(.top, 6)
    }

    // MARK: - 画面

    private var videoArea: some View {
        GeometryReader { geo in
            ZStack {
                if !media.hasItem {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color(hex: "#141B23"))
                    VStack(spacing: 10) {
                        Image(systemName: "film.stack")
                            .font(.system(size: 38))
                            .foregroundStyle(.white.opacity(0.25))
                        Text("选一个本地视频或音频文件")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.4))
                        Button {
                            showingImporter = true
                        } label: {
                            Text("从文件中选择")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(Color(hex: "#38BDF8").opacity(0.35)))
                        }
                    }
                } else {
                    PlayerLayerView(player: media.player)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                    SubtitleOverlay(original: media.text.isEmpty ? media.frozenText : media.text,
                                    translation: translatorBridge.output,
                                    containerSize: geo.size)
                }
            }
        }
        .frame(height: 280)
    }

    // MARK: - 文本

    private var subtitleReadout: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(media.text.isEmpty ? "（等待播放…）" : media.text)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(media.text.isEmpty ? 0.25 : 0.6))
                .lineLimit(2)

            if !translatorBridge.output.isEmpty {
                Text(translatorBridge.output)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color(hex: "#7DD3FC"))
                    .lineLimit(2)
            }

            if let error = media.errorMessage ?? translatorBridge.errorMessage {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundStyle(.red.opacity(0.85))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.04)))
    }

    // MARK: - 控制

    private var controls: some View {
        VStack(spacing: 10) {
            Slider(value: $progress, in: 0...max(duration, 0.01)) { editing in
                if !editing {
                    let time = CMTime(seconds: progress, preferredTimescale: 600)
                    media.player.seek(to: time)
                }
            }
            .tint(Color(hex: "#38BDF8"))

            HStack(spacing: 22) {
                Button {
                    showingImporter = true
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                }

                Button {
                    togglePlay()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(Circle().fill(Color(hex: "#38BDF8")))
                }

                Button {
                    settings.resetPosition()
                } label: {
                    Image(systemName: "scope")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
        }
    }

    private func togglePlay() {
        if isPlaying {
            media.pause()
            isPlaying = false
        } else {
            Task {
                guard await media.requestPermission() else { return }
                media.play()
                isPlaying = true
            }
        }
    }

    private func updateProgress() {
        guard let item = media.player.currentItem else { return }
        let seconds = media.player.currentTime().seconds
        if seconds.isFinite { progress = seconds }
        let total = item.duration.seconds
        if total.isFinite, total > 0 { duration = total }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            translatorBridge.reset()
            Task {
                guard await media.requestPermission() else { return }
                await media.open(url: url,
                                 localeID: settings.source.speechLocale,
                                 onDevice: settings.onDeviceRecognition)
                translatorBridge.bind(media: media)
                media.play()
                isPlaying = true
            }
        case .failure(let error):
            media.errorMessage = "选择文件失败：\(error.localizedDescription)"
        }
    }

    private enum LanguageSlot { case source, target }

    private func languageChip(for slot: LanguageSlot) -> some View {
        let current = slot == .source ? settings.source : settings.target
        return Menu {
            ForEach(AppLanguage.allCases) { language in
                Button(language.title) {
                    if slot == .source { settings.source = language } else { settings.target = language }
                    translatorBridge.reset()
                    // 播放中切换识别语言需重新载入文件
                }
            }
        } label: {
            Text(current.shortTitle)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(.white.opacity(0.12)))
        }
    }
}

// MARK: - 翻译桥

@MainActor
final class MediaTranslationBridge: ObservableObject {
    @Published private(set) var output: String = ""
    @Published var errorMessage: String?

    private var session: TranslationSession?
    private weak var media: MediaPlayerRecognizer?
    private var cancellable: Task<Void, Never>?

    func attach(_ session: TranslationSession) async {
        self.session = session
        try? await session.prepareTranslation()
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        self.session = nil
    }

    func bind(media: MediaPlayerRecognizer) {
        self.media = media
        cancellable?.cancel()
        cancellable = Task { [weak self] in
            var last = ""
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self else { return }
                let current = media.text
                guard !current.isEmpty, current != last else { continue }
                last = current
                await self.translate(current)
            }
        }
    }

    func translate(_ text: String) async {
        guard let session else { return }
        do {
            let response = try await session.translate(text)
            output = response.targetText
        } catch {
            errorMessage = "翻译失败：\(error.localizedDescription)"
        }
    }

    func reset() {
        output = ""
        errorMessage = nil
    }
}

// MARK: - 视频渲染层

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PlayerUIView, context: Context) {
        uiView.playerLayer.player = player
    }
}

final class PlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}
