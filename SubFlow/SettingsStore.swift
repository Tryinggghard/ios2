import SwiftUI
import Translation

/// 全部可配置项，自动持久化到 UserDefaults
@MainActor
final class SettingsStore: ObservableObject {

    @Published var source: AppLanguage { didSet { store("source", source.rawValue) } }
    @Published var target: AppLanguage { didSet { store("target", target.rawValue) } }

    @Published var fontSize: Double { didSet { store("fontSize", fontSize) } }
    @Published var textColorHex: String { didSet { store("textColorHex", textColorHex) } }
    @Published var backgroundOpacity: Double { didSet { store("bgOpacity", backgroundOpacity) } }
    @Published var showOriginal: Bool { didSet { store("showOriginal", showOriginal) } }
    @Published var boldText: Bool { didSet { store("boldText", boldText) } }
    @Published var offsetX: Double { didSet { store("offsetX", offsetX) } }
    @Published var offsetY: Double { didSet { store("offsetY", offsetY) } }
    @Published var onDeviceRecognition: Bool { didSet { store("onDevice", onDeviceRecognition) } }

    private let defaults = UserDefaults.standard

    init() {
        let d = UserDefaults.standard

        let storedSource = d.string(forKey: "source").flatMap(AppLanguage.init(rawValue:))
        let storedTarget = d.string(forKey: "target").flatMap(AppLanguage.init(rawValue:))

        source = storedSource ?? .en
        target = storedTarget ?? .zh

        let size = d.double(forKey: "fontSize")
        fontSize = size > 0 ? size : 26

        textColorHex = d.string(forKey: "textColorHex") ?? "#FFFFFF"

        let opacity = d.object(forKey: "bgOpacity") as? Double
        backgroundOpacity = opacity ?? 0.35

        let showOriginalValue = d.object(forKey: "showOriginal") as? Bool
        showOriginal = showOriginalValue ?? true

        let boldValue = d.object(forKey: "boldText") as? Bool
        boldText = boldValue ?? true

        offsetX = d.double(forKey: "offsetX")
        offsetY = d.double(forKey: "offsetY")

        let onDeviceValue = d.object(forKey: "onDevice") as? Bool
        onDeviceRecognition = onDeviceValue ?? false
    }

    var textColor: Color {
        get { Color(hex: textColorHex) }
        set { textColorHex = newValue.hexString }
    }

    var translationConfiguration: TranslationSession.Configuration {
        TranslationSession.Configuration(source: source.translationLocale,
                                         target: target.translationLocale)
    }

    func swapLanguages() {
        guard source != target else { return }
        let s = source
        source = target
        target = s
    }

    func resetPosition() {
        offsetX = 0
        offsetY = 0
    }

    private func store(_ key: String, _ value: Any) {
        defaults.set(value, forKey: key)
    }
}
