import Foundation
@preconcurrency import AVFoundation
@preconcurrency import Speech

/// 供音频线程使用的轻量桥接容器（避免主线程隔离冲突）
private final class AudioTapBox: @unchecked Sendable {
    var request: SFSpeechAudioBufferRecognitionRequest?
}

/// 麦克风采集 + 流式语音识别（SFSpeechRecognizer）
@MainActor
final class SpeechRecognizer: ObservableObject {

    @Published private(set) var text: String = ""
    @Published private(set) var frozenText: String = ""
    @Published private(set) var isRunning = false
    @Published private(set) var level: Float = 0
    @Published var errorMessage: String?

    private let audioEngine = AVAudioEngine()
    private let tapBox = AudioTapBox()
    private var task: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?
    private var localeID: String = "en-US"
    private var useOnDevice: Bool = false
    private var restartTimer: Task<Void, Never>?
    private var isRestarting = false

    // MARK: - 权限

    func requestPermissions() async -> Bool {
        let speechStatus = await withCheckedContinuation { (cont: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        guard speechStatus == .authorized else {
            errorMessage = "语音识别未授权，请到 设置 > 隐私 中开启"
            return false
        }

        let micAllowed = await AVAudioApplication.requestRecordPermission()
        guard micAllowed else {
            errorMessage = "麦克风未授权，请到 设置 > 隐私 中开启"
            return false
        }
        return true
    }

    // MARK: - 启停

    func start(localeID: String, onDevice: Bool) {
        self.localeID = localeID
        self.useOnDevice = onDevice
        text = ""
        frozenText = ""
        errorMessage = nil

        do {
            try beginSession()
            isRunning = true
            schedulePeriodicRestart()
        } catch {
            errorMessage = "启动失败：\(error.localizedDescription)"
            stop()
        }
    }

    func stop() {
        restartTimer?.cancel()
        restartTimer = nil
        isRunning = false
        level = 0
        tearDownSession()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// 切换语言时热重启
    func changeLanguage(localeID: String) {
        guard isRunning, localeID != self.localeID else { return }
        self.localeID = localeID
        do {
            try restartSession()
        } catch {
            errorMessage = "切换语言失败：\(error.localizedDescription)"
        }
    }

    // MARK: - 内部

    private func beginSession() throws {
        let session = AVAudioSession.sharedInstance()
        // playAndRecord + mixWithOthers：自己外放视频的同时仍能收到麦克风
        try session.setCategory(.playAndRecord,
                                mode: .default,
                                options: [.mixWithOthers, .defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)

        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeID)),
              recognizer.isAvailable else {
            throw NSError(domain: "SubFlow", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "当前语言识别器不可用"])
        }
        self.recognizer = recognizer

        tearDownSession()

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.taskHint = .dictation
        req.addsPunctuation = true
        req.requiresOnDeviceRecognition = useOnDevice && recognizer.supportsOnDeviceRecognition
        tapBox.request = req

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let result {
                    self.text = result.bestTranscription.formattedString
                }
                if error != nil {
                    if self.isRunning { self.restartSoon() }
                    return
                }
                if result?.isFinal == true, self.isRunning {
                    self.restartSoon()
                }
            }
        }

        let input = audioEngine.inputNode
        let format = input.inputFormat(forBus: 0)
        input.removeTap(onBus: 0)

        let box = tapBox
        let publish: (Float) -> Void = { value in
            Task { @MainActor [weak self] in self?.level = value }
        }

        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            box.request?.append(buffer)
            if let value = SpeechRecognizer.normalizedLevel(of: buffer) {
                publish(value)
            }
        }

        audioEngine.prepare()
        try audioEngine.start()
    }

    private func restartSession() throws {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        tearDownSession()
        try beginSession()
    }

    private func tearDownSession() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        tapBox.request?.endAudio()
        tapBox.request = nil
        task?.cancel()
        task = nil
    }

    /// 识别器有单次时长上限，主动滚动重启，避免中途断流
    private func schedulePeriodicRestart() {
        restartTimer?.cancel()
        restartTimer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 50 * 1_000_000_000)
                guard let self, self.isRunning else { return }
                self.restartSoon()
            }
        }
    }

    private func restartSoon() {
        guard isRunning, !isRestarting else { return }
        isRestarting = true
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self, self.isRunning else { return }
            if !self.text.isEmpty {
                self.frozenText = self.text
            }
            self.text = ""
            do {
                try self.restartSession()
            } catch {
                self.errorMessage = "识别中断：\(error.localizedDescription)"
            }
            self.isRestarting = false
        }
    }

    // MARK: - 音量

    private nonisolated static func normalizedLevel(of buffer: AVAudioPCMBuffer) -> Float? {
        guard let channel = buffer.floatChannelData?[0] else { return nil }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return nil }

        var sum: Float = 0
        for i in 0..<frames {
            let v = channel[i]
            sum += v * v
        }
        let rms = sqrt(sum / Float(frames))
        let db = 20 * log10(max(rms, 0.000_01))
        return max(0, min(1, (db + 50) / 50))
    }
}
