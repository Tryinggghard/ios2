import Foundation
import Translation

/// 基于 Apple Translation 框架的离线翻译（中日韩英）
@MainActor
final class Translator: ObservableObject {

    @Published private(set) var output: String = ""
    @Published private(set) var isPreparing: Bool = false
    @Published var errorMessage: String?

    private var session: TranslationSession?
    private var pending: Task<Void, Never>?
    private var lastSourceText: String = ""

    /// 由 .translationTask 注入，并保持 session 存活
    func attach(_ session: TranslationSession) async {
        self.session = session
        self.errorMessage = nil
        self.isPreparing = true
        do {
            // 首次使用会触发语言包下载（需联网一次）
            try await session.prepareTranslation()
        } catch {
            self.errorMessage = "语言包未就绪：\(error.localizedDescription)"
        }
        self.isPreparing = false

        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        self.session = nil
    }

    func translate(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard trimmed != lastSourceText else { return }
        lastSourceText = trimmed

        pending?.cancel()
        pending = Task { [weak self] in
            // 防抖，避免每个识别中间结果都打一次翻译
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self, !Task.isCancelled else { return }
            guard let session = self.session else { return }
            do {
                let response = try await session.translate(trimmed)
                guard !Task.isCancelled else { return }
                self.output = response.targetText
                self.errorMessage = nil
            } catch {
                self.errorMessage = "翻译失败：\(error.localizedDescription)"
            }
        }
    }

    func reset() {
        pending?.cancel()
        pending = nil
        output = ""
        lastSourceText = ""
        errorMessage = nil
    }
}
