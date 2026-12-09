# 浮字 SubFlow · iOS 实时字幕翻译 App

麦克风收音 → 流式语音识别 → 设备端翻译 → 可自定义样式的中文字幕浮层。
支持语言：中文 / 日本語 / 한국어 / English，四种语言任意互译。

---

## 一、先说清楚的硬限制

**iOS 无法抓取系统声音。** 苹果没有向第三方 App 开放任何"系统音频捕获"接口：

- 别的 App（抖音、B站、YouTube、腾讯视频）播放的声音，本 App 拿不到；
- 私有 API（如 `AVSystemController`、`CADisplayLink` 混音方案）会直接审核打回，企业签名也跑不稳；
- 唯一的官方音频捕获只有 ReplayKit 的"屏幕录制"，它录的是**自己 App 内**的画面与声音，同样录不到别人。

所以本项目采用**麦克风采集外放声音**的方案：
手机外放视频 → 麦克风拾音 → 识别 → 翻译 → 字幕。

限制：**戴耳机时收不到声音**，必须外放；嘈杂环境准确率会下降。这是物理限制，不是实现问题。

## 但本地视频可以做到干净抓取

App 内提供了**「本地视频」模式**：从「文件」App 里选一段视频或音频，App 用 AVPlayer 自己播放，并通过 `MTAudioProcessingTap`（PostEffects）直接接管音轨 PCM 数据喂给识别器。

这条路：

- ✅ 不经过麦克风，**零环境噪声**，戴耳机照样出字幕
- ✅ 音质是原始音轨，识别准确率远高于外放收音
- ✅ 播放、暂停、拖动进度条，字幕跟着走
- ❌ 只能是自己 App 内播放的文件，仍然碰不到抖音/B站/YouTube 的声音

原理：`AVMutableAudioMixInputParameters.audioTapProcessor` 挂上 tap，每帧 PCM 在 `process` 回调里拿到，直接 `request.append(buffer)`。这一层音轨数据在 App 内是完全合法的。


如果一定要"零延迟、无环境噪声"，唯一干净的做法是后续加一个**内置播放器模式**（App 内 AVPlayer 播放本地/在线视频，直接取音频轨，不经过麦克风），需要再加一步。

---

## 二、需要什么

| 项目 | 说明 |
| --- | --- |
| 编译环境 | **必须是 Mac** + Xcode 16 或更高。Windows 上无法编译 iOS App，这是苹果工具链限制 |
| 开发者账号 | 真机调试用免费 Apple ID 即可（7 天有效期）；上架 App Store 需 99 美元/年 |
| 系统版本 | iOS 17.4+（Apple Translation 框架要求），建议 iOS 18 |
| 运行时权限 | 麦克风、语音识别（工程已内置用途说明文案） |
| 网络 | 仅首次切换语言时需联网下载系统翻译语言包，之后全程离线 |

代码本身不需要任何第三方依赖、不需要 API Key、不需要付费服务。

---

## 三、开工跑起来的步骤

1. 把整个 `SubFlow` 文件夹拷到 Mac 上；
2. 双击 `SubFlow.xcodeproj` 打开；
3. 左侧选中项目 → TARGETS `SubFlow` → Signing & Capabilities：
   - Team 选你自己的 Apple ID；
   - Bundle Identifier 改成你自己的，例如 `com.zheng.subflow`（`com.example.*` 会被拒）；
4. 顶部设备选择一台**真机**（模拟器的麦克风与语音识别经常不工作）；
5. `Cmd + R` 运行。

首次运行会依次弹出：语音识别授权 → 麦克风授权，全部允许。

---

## 四、使用

1. 底部左侧选「识别」语言（说话/视频的语言），右侧选「翻译」语言；
2. 点中间圆形麦克风按钮开始，手机外放视频，字幕实时出；
3. 在预览画面里**直接拖动字幕**调整位置，位置自动记住；
4. 右上角滑杆按钮进入样式页：字号 14–56、文字颜色（含预设色）、背景不透明度、加粗、是否同时显示原文、位置复位；
5. 设置里有「离线识别」开关，打开前需先在 系统设置 > 通用 > 键盘 > 听写 里下载对应语言。

---

## 五、代码结构

```
SubFlow/
├─ SubFlow.xcodeproj/            Xcode 工程（Xcode 16 文件夹同步格式）
└─ SubFlow/
   ├─ SubFlowApp.swift           入口
   ├─ Models.swift               语言定义、颜色与十六进制互转
   ├─ SettingsStore.swift        全部可配置项 + 持久化
   ├─ SpeechRecognizer.swift     麦克风采集 + SFSpeechRecognizer 流式识别
   ├─ Translator.swift           Apple Translation 设备端翻译（带防抖）
   ├─ SubtitleOverlay.swift      可拖动的字幕浮层
   ├─ StyleSheet.swift           字幕样式设置页
   ├─ TapProcessor.swift         MTAudioProcessingTap：把 AVPlayer 音轨截出来
   ├─ MediaPlayerRecognizer.swift本地视频播放 + 音轨直取识别
   ├─ MediaPlayerScreen.swift    本地视频字幕界面
   └─ ContentView.swift          主界面（麦克风模式）
```

核心逻辑说明：

- **识别**：`SFSpeechAudioBufferRecognitionRequest` 流式识别，`shouldReportPartialResults` 出中间结果，字幕跟着走；识别器有单次时长上限，代码里每 50 秒主动滚动重启，不会中途断流。
- **翻译**：`.translationTask` 注入 `TranslationSession`，`prepareTranslation()` 触发语言包下载，翻译请求做 300ms 防抖，避免每个中间结果都打一次。
- **音频会话**：`.playAndRecord` + `.mixWithOthers`，这样 App 录音时你自己外放的视频声音不会被掐断。

---

## 六、已知坑

- 模拟器上语音识别基本不可用，务必真机测；
- 首次翻译某语言对时会有 1–3 秒的"语言包准备中"，属正常；
- Apple Translation 对 ja↔ko 这种跨语系组合质量一般，能翻但不惊艳，要更好质量得接大模型 API；
- 后台运行会被系统挂起，锁屏即停止，这是 iOS 后台音频策略，无解。
