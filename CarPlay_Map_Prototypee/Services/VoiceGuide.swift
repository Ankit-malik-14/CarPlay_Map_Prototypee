//
//  VoiceGuide.swift
//  CarPlay_Map_Prototypee
//
//  Speaks navigation prompts in the selected persona. Uses the natural on-device voice
//  (KokoroSpeaker) when it's loaded and falls back to the system synthesizer otherwise.
//  Owns the audio session, so music or podcasts duck only while a prompt is playing and
//  come back after. The same instance will serve CarPlay, which routes the audio to the car.
//

import AVFoundation
import Observation
import UIKit

@Observable
final class VoiceGuide: NSObject {
    private static let personaKey = "voicePersona"

    var persona: VoicePersona {
        didSet { UserDefaults.standard.set(persona.rawValue, forKey: Self.personaKey) }
    }

    /// True once the natural voices have loaded; until then the system voice speaks.
    private(set) var naturalVoicesReady = false

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let natural = KokoroSpeaker()
    @ObservationIgnored private var speakTask: Task<Void, Never>?

    override init() {
        persona = UserDefaults.standard.string(forKey: Self.personaKey).flatMap(VoicePersona.init(rawValue:)) ?? .calm
        super.init()
        synthesizer.delegate = self
        natural.onFinish = { [weak self] in self?.deactivateSessionIfIdle() }
    }

    /// Loads the natural voices in the background. Safe to call more than once.
    func prepare() async {
        await natural.load()
        naturalVoicesReady = natural.isReady
    }

    func speak(_ prompt: VoicePrompt) {
        say(persona.markup(for: prompt), as: persona)
    }

    func preview(_ persona: VoicePersona) {
        say(persona.previewMarkup, as: persona)
    }

    func stop() {
        speakTask?.cancel()
        natural.stop()
        synthesizer.stopSpeaking(at: .immediate)
        deactivateSessionIfIdle()
    }

    private func say(_ markup: String, as persona: VoicePersona) {
        guard !markup.isEmpty else { return }
        // A newer prompt replaces an older one.
        speakTask?.cancel()
        natural.stop()
        // Stopping at a word boundary avoids a clipped syllable.
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .word) }
        activateSession()
        speakTask = Task {
            // Kokoro reads plain text; commas and full stops in the lines give it its pauses.
            // It runs on the GPU, which iOS blocks in the background, so a locked phone uses the system voice.
            var spoke = false
            if UIApplication.shared.applicationState != .background {
                spoke = await natural.speak(SSML.plainText(markup),
                                            voiceID: persona.naturalVoiceID,
                                            rate: persona.naturalRate,
                                            pitchCents: persona.naturalPitchCents)
            }
            guard !spoke, !Task.isCancelled else { return }
            speakWithSystemVoice(markup, as: persona)
        }
    }

    /// Fallback: the built-in synthesizer with the persona's SSML pauses, rate and pitch.
    private func speakWithSystemVoice(_ markup: String, as persona: VoicePersona) {
        // If the system rejects the markup, speak the same words plainly rather than nothing.
        let utterance = AVSpeechUtterance(ssmlRepresentation: SSML.document(markup))
            ?? AVSpeechUtterance(string: SSML.plainText(markup))
        utterance.voice = persona.voice
        utterance.rate = persona.rate
        utterance.pitchMultiplier = persona.pitch
        synthesizer.speak(utterance)
    }

    // MARK: Audio session

    /// .voicePrompt is the mode Apple provides for navigation prompts: it ducks other audio
    /// and pauses spoken audio (podcasts, audiobooks) rather than talking over them.
    private func activateSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt,
                                 options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? session.setActive(true)
    }

    private func deactivateSessionIfIdle() {
        guard !synthesizer.isSpeaking, !natural.isPlaying else { return }
        natural.pauseEngine()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

extension VoiceGuide: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.deactivateSessionIfIdle() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.deactivateSessionIfIdle() }
    }
}
