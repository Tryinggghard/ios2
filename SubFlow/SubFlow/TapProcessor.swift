import Foundation
import AVFoundation
import Speech

/// 把 AVPlayer 的音轨实时"接管"出来，喂给语音识别。
/// 走 MTAudioProcessingTap（PostEffects），不经过麦克风，音质原始干净。
final class TapProcessor {

    private let lock = NSLock()
    private var _request: SFSpeechAudioBufferRecognitionRequest?
    private var format: AVAudioFormat?

    var request: SFSpeechAudioBufferRecognitionRequest? {
        get { lock.lock(); defer { lock.unlock() }; return _request }
        set { lock.lock(); _request = newValue; lock.unlock() }
    }

        func prepare(with description: AudioStreamBasicDescription) {
        var desc = description
        format = AVAudioFormat(streamDescription: &desc)
    }

    func process(bufferList: UnsafeMutablePointer<AudioBufferList>, frames: CMItemCount) {
        guard frames > 0, let format, let request else { return }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: AVAudioFrameCount(frames)) else { return }
        buffer.frameLength = AVAudioFrameCount(frames)

        let src = UnsafeMutableAudioBufferListPointer(bufferList)
        let dst = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)

        for index in 0..<min(src.count, dst.count) {
            guard let srcData = src[index].mData, let dstData = dst[index].mData else { continue }
            memcpy(dstData, srcData, Int(src[index].mDataByteSize))
        }

        request.append(buffer)
    }

    /// 创建 tap 并返回，生命周期由 MTAudioProcessingTap 持有
    func makeTap() -> MTAudioProcessingTap? {
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: Unmanaged.passRetained(self).toOpaque(),
            init: tapInit,
            finalize: tapFinalize,
            prepare: tapPrepare,
            unprepare: tapUnprepare,
            process: tapProcess
        )

        var tapOut: Unmanaged<MTAudioProcessingTap>?
        let status = MTAudioProcessingTapCreate(kCFAllocatorDefault,
                                                &callbacks,
                                                kMTAudioProcessingTapCreationFlag_PostEffects,
                                                &tapOut)
        guard status == noErr, let tapOut else { return nil }
        return tapOut.takeRetainedValue()
    }
}

// MARK: - C 回调

private func tapInit(tap: MTAudioProcessingTap,
                     clientInfo: UnsafeMutableRawPointer?,
                     tapStorageOut: UnsafeMutablePointer<UnsafeMutableRawPointer?>) {
    tapStorageOut.pointee = clientInfo
}

private func tapFinalize(tap: MTAudioProcessingTap) {
    Unmanaged<TapProcessor>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release()
}

private func tapPrepare(tap: MTAudioProcessingTap,
                        maxFrames: CMItemCount,
                        processingFormat: UnsafePointer<AudioStreamBasicDescription>) {
    let processor = Unmanaged<TapProcessor>
        .fromOpaque(MTAudioProcessingTapGetStorage(tap))
        .takeUnretainedValue()
    processor.prepare(with: processingFormat.pointee)
}

private func tapUnprepare(tap: MTAudioProcessingTap) {}

private func tapProcess(tap: MTAudioProcessingTap,
                        numberFrames: CMItemCount,
                        flags: MTAudioProcessingTapFlags,
                        bufferListInOut: UnsafeMutablePointer<AudioBufferList>,
                        numberFramesOut: UnsafeMutablePointer<CMItemCount>,
                        flagsOut: UnsafeMutablePointer<MTAudioProcessingTapFlags>) {
    let status = MTAudioProcessingTapGetSourceAudio(tap, numberFrames, bufferListInOut,
                                                    flagsOut, nil, numberFramesOut)
    guard status == noErr else { return }

    let processor = Unmanaged<TapProcessor>
        .fromOpaque(MTAudioProcessingTapGetStorage(tap))
        .takeUnretainedValue()
    processor.process(bufferList: bufferListInOut, frames: numberFramesOut.pointee)
}
