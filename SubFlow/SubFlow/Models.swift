import SwiftUI
import UIKit
import Translation

/// 支持的语言：中日韩英
enum AppLanguage: String, CaseIterable, Identifiable {
    case zh, ja, ko, en

    var id: String { rawValue }

    var title: String {
        switch self {
        case .zh: return "中文"
        case .ja: return "日本語"
        case .ko: return "한국어"
        case .en: return "English"
        }
    }

    var shortTitle: String {
        switch self {
        case .zh: return "中"
        case .ja: return "日"
        case .ko: return "韩"
        case .en: return "EN"
        }
    }

    /// SFSpeechRecognizer 使用的 locale
    var speechLocale: String {
        switch self {
        case .zh: return "zh-CN"
        case .ja: return "ja-JP"
        case .ko: return "ko-KR"
        case .en: return "en-US"
        }
    }

    /// Apple Translation 使用的语言
    var translationLocale: Locale.Language {
        switch self {
        case .zh: return Locale.Language(identifier: "zh-Hans")
        case .ja: return Locale.Language(identifier: "ja")
        case .ko: return Locale.Language(identifier: "ko")
        case .en: return Locale.Language(identifier: "en")
        }
    }
}

// MARK: - Color <-> Hex

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)

        let r, g, b, a: Double
        switch cleaned.count {
        case 8:
            r = Double((value >> 24) & 0xFF) / 255
            g = Double((value >> 16) & 0xFF) / 255
            b = Double((value >> 8) & 0xFF) / 255
            a = Double(value & 0xFF) / 255
        case 6:
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
            a = 1
        default:
            r = 1; g = 1; b = 1; a = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    var hexString: String {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard ui.getRed(&r, green: &g, blue: &b, alpha: &a) else { return "#FFFFFF" }
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }
}
