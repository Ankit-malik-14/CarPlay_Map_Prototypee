//
//  KokoroSpeaker.swift
//  CarPlay_Map_Prototypee
//
//  Natural on-device voices: Kokoro-82M through Google's MediaPipe Text-to-Speech.
//  Everything runs on the phone (no network, no API key). The model loads once in the
//  background; until it's ready, or if anything fails, VoiceGuide falls back to the
//  system voice, so a prompt is never silent.
//
//  Kokoro's speaking rate is fixed per engine, so per-persona speed and a small pitch
//  shift are applied at playback with AVAudioUnitTimePitch instead.
//

import AVFoundation
import MediaPipeTasksAudio

final class KokoroSpeaker {
    /// Bundled model. Keep the original file name: MediaPipe uses it to detect the model type.
    private static let modelName = "kokoro_int8_gpu_fp16"

    private(set) var isReady = false
    private(set) var isPlaying = false
    /// Called on the main actor when a prompt finishes or is stopped.
    var onFinish: (() -> Void)?

    private var tts: TextToSpeech?
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private var connectedFormat: AVAudioFormat?
    /// Bumped on every new prompt or stop, so a late completion from an older buffer is ignored.
    private var generation = 0

    init() {
        engine.attach(player)
        engine.attach(timePitch)
    }

    /// Loads the model off the main thread. Tries the GPU first, then the CPU
    /// (the Simulator and some devices have no usable GPU path).
    func load() async {
        guard tts == nil,
              let path = Bundle.main.path(forResource: Self.modelName, ofType: "litertlm") else { return }
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("KokoroTTS", isDirectory: true)
        if let cache { try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true) }

        for delegate in [TTSHardwareDelegate.gpu, .cpu] {
            let options = TextToSpeechOptions(baseOptions: TTSBaseOptions(modelAssetPath: path, delegate: delegate),
                                              cacheDirectory: cache?.path)
            if let loaded = try? await Task.detached(priority: .utility, operation: {
                try TextToSpeech(options: options)
            }).value {
                tts = loaded
                isReady = true
                return
            }
        }
    }

    /// Synthesizes and plays `text`. Returns false when it couldn't (model not loaded,
    /// synthesis failed, audio engine wouldn't start) so the caller can fall back.
    func speak(_ text: String, voiceID: String, rate: Float, pitchCents: Float) async -> Bool {
        guard let tts else { return false }
        stop()
        let token = generation

        guard let result = try? await tts.synthesizeAsync(text, options: SynthesisOptions(voiceId: voiceID)) else {
            return false
        }
        // A newer prompt or a stop arrived while this one was being generated: drop it quietly.
        guard token == generation, !Task.isCancelled else { return true }
        guard let buffer = Self.buffer(from: result) else { return false }

        connect(buffer.format)
        timePitch.rate = rate
        timePitch.pitch = pitchCents
        if !engine.isRunning { try? engine.start() }
        guard engine.isRunning else { return false }

        isPlaying = true
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in self?.finished(token) }
        }
        player.play()
        return true
    }

    /// Stops playback. A generation still running finishes in the background and is discarded
    /// (MediaPipe's cancel() isn't used: it's unclear whether it would also cancel the next request).
    func stop() {
        generation += 1
        if isPlaying {
            player.stop()
            isPlaying = false
        }
    }

    /// Lets the audio session deactivate cleanly; the next prompt restarts the engine.
    func pauseEngine() {
        if engine.isRunning { engine.pause() }
    }

    private func finished(_ token: Int) {
        guard token == generation else { return }
        isPlaying = false
        onFinish?()
    }

    private func connect(_ format: AVAudioFormat) {
        guard connectedFormat != format else { return }
        engine.stop()
        engine.connect(player, to: timePitch, format: format)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)
        connectedFormat = format
    }

    /// MediaPipe returns mono Float32 samples in [-1, 1].
    private static func buffer(from result: AudioResult) -> AVAudioPCMBuffer? {
        guard !result.samples.isEmpty,
              let format = AVAudioFormat(standardFormatWithSampleRate: Double(result.sampleRateHz), channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(result.samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = buffer.frameCapacity
        result.samples.withUnsafeBufferPointer { samples in
            guard let base = samples.baseAddress else { return }
            channel.update(from: base, count: samples.count)
        }
        return buffer
    }
}
