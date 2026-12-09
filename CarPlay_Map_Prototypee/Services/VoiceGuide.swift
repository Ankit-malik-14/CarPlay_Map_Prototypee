//
//  VoiceGuide.swift
//  CarPlay_Map_Prototypee
//
//  Speaks navigation prompts in the selected persona. Owns the speech synthesizer and the
//  audio session, so music or podcasts duck only while a prompt is playing and come back
//  after. The same instance will serve CarPlay, which routes the audio to the car.
//

import AVFoundation
import Observation

@Observable
final class VoiceGuide: NSObject {
    private static let personaKey = "voicePersona"

    var persona: VoicePersona {
        didSet { UserDefaults.standard.set(persona.rawValue, forKey: Self.personaKey) }
    }

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()

    override init() {
        persona = UserDefaults.standard.string(forKey: Self.personaKey).flatMap(VoicePersona.init(rawValue:)) ?? .calm
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ prompt: VoicePrompt) {
        say(persona.markup(for: prompt), as: persona)
    }

    func preview(_ persona: VoicePersona) {
        say(persona.previewMarkup, as: persona)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func say(_ markup: String, as persona: VoicePersona) {
        guard !markup.isEmpty else { return }
        activateSession()
        // A newer prompt replaces an older one; stopping at a word boundary avoids a clipped syllable.
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .word) }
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
        guard !synthesizer.isSpeaking else { return }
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
