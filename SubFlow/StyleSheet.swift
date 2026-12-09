import SwiftUI

/// 字幕样式设置
struct StyleSheet: View {
    @EnvironmentObject private var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    private let presets: [String] = ["#FFFFFF", "#FFE066", "#7DD3FC", "#34D399", "#FF6B9A"]

    var body: some View {
        NavigationStack {
            Form {
                Section("字幕文字") {
                    HStack {
                        Text("字号")
                        Slider(value: $settings.fontSize, in: 14...56, step: 1)
                        Text("\(Int(settings.fontSize))")
                            .monospacedDigit()
                            .frame(width: 32, alignment: .trailing)
                            .foregroundStyle(.secondary)
                    }

                    colorRow
                    Toggle("加粗", isOn: $settings.boldText)
                    Toggle("同时显示原文", isOn: $settings.showOriginal)

                    HStack {
                        Text("背景不透明度")
                        Slider(value: $settings.backgroundOpacity, in: 0...0.9)
                    }
                }

                Section("位置") {
                    Button("字幕回到中间") {
                        settings.resetPosition()
                    }
                    Text("在预览画面里直接拖动字幕即可调整位置，位置会自动记住。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("识别与翻译") {
                    Toggle("离线识别（需先下载语音包）", isOn: $settings.onDeviceRecognition)
                    LabeledContent("翻译引擎", value: "Apple 设备端翻译")
                    Text("首次切换语言时系统会联网下载对应语言包，之后全程离线可用。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("说明") {
                    Text("iOS 不允许第三方 App 抓取其它 App 的系统声音，因此本应用通过麦克风采集外放声音来生成字幕。戴耳机时麦克风收不到声音，需外放。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("字幕样式")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private var colorRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("颜色")
                Spacer()
                ColorPicker("", selection: $settings.textColor, supportsOpacity: false)
                    .labelsHidden()
            }
            HStack(spacing: 12) {
                ForEach(presets, id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 26, height: 26)
                        .overlay(
                            Circle().stroke(.white.opacity(settings.textColorHex.uppercased() == hex ? 0.9 : 0),
                                            lineWidth: 2)
                        )
                        .onTapGesture { settings.textColorHex = hex }
                }
            }
        }
    }
}
