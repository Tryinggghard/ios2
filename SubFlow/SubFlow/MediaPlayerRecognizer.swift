import Foundation
import AVFoundation
import Speech

/// 本地视频（或音频）播放 + 音轨直取识别
@MainActor
final class MediaPlayerRecognizer: ObservableObject {

    @Published private(set) var text: String = ""
    @Published private(set) var frozenText: String = ""
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var hasItem: Bool = false
    @Published private(set) var fileName: String = ""
    @Published var errorMessage: String?

    let player = AVPlayer()

    private var processor: TapProcessor?
    private var task: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var localeID: String = "en-US"
    private var useOnDevice: Bool = false
    private var isRestarting = false

    // MARK: - 权限（只要语音识别，不要麦克风）

    func requestPermission() async -> Bool {
        let status = await withCheckedContinuation {
            (cont: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        guard status == .authorized else {
            errorMessage = "语音识别未授权，请到 设置 > 隐私 中开启"
            return false
        }
        return true
    }

    // MARK: - 载入文件

    func open(url: URL, localeID: String, onDevice: Bool) async {
        stop()
        self.localeID = localeID
        self.useOnDevice = onDevice
        fileName = url.lastPathComponent
        errorMessage = nil

        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        let asset = AVURLAsset(url: url)
        do {
            guard let audioTrack = try await asset.loadTracks(withMediaType: .audio).first else {
                errorMessage = "这个文件没有音轨，没法生成字幕"
                return
            }

            let processor = TapProcessor()
            guard let tap = processor.makeTap() else {
                errorMessage = "音频处理初始化失败"
                return
            }
            self.processor = processor

            let params = AVMutableAudioMixInputParameters(track: audioTrack)
            params.audioTapProcessor = tap
            let mix = AVMutableAudioMix()
            mix.inputParameters = [params]

            let item = AVPlayerItem(asset: asset)
            item.audioMix = mix
            player.replaceCurrentItem(with: item)
            hasItem = true

            beginRecognition()
            isRunning = true
        } catch {
            errorMessage = "加载失败：\(error.localizedDescription)"
        }
    }

    func play() {
        player.play()
        if let item = player.currentItem {
            NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: item,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.text = "" }
            }
        }
    }

    func pause() { player.pause() }

    func stop() {
        player.pause()
        task?.cancel()
        task = nil
        request?.endAudio()
        request = nil
        processor?.request = nil
        processor = nil
        isRunning = false
        hasItem = false
        text = ""
        frozenText = ""
    }

    // MARK: - 识别

    private func beginRecognition() {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeID)),
              recognizer.isAvailable else {
            errorMessage = "当前语言识别器不可用"
            return
        }

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.taskHint = .dictation
        req.addsPunctuation = true
        req.requiresOnDeviceRecognition = useOnDevice && recognizer.supportsOnDeviceRecognition

        request = req
        processor?.request = req

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let result {
                    self.text = result.bestTranscription.formattedString
                }
                if error != nil || result?.isFinal == true {
                    if self.isRunning { self.rollingRestart() }
                }
            }
        }
    }

    /// 识别器有单次时长上限，播放中无缝换一个请求继续
    private func rollingRestart() {
        guard isRunning, !isRestarting else { return }
        isRestarting = true
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard let self, self.isRunning else { return }
            if !self.text.isEmpty { self.frozenText = self.text }
            self.text = ""
            self.task?.cancel()
            self.task = nil
            self.request?.endAudio()
            self.beginRecognition()
            self.isRestarting = false
        }
    }
}
