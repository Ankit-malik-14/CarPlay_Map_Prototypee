//
//  VoicePersona.swift
//  CarPlay_Map_Prototypee
//
//  Navigation voice personalities. Each one is an installed female system voice
//  (AVSpeechSynthesisVoice) styled with its own rate and pitch, plus its own wording
//  around MapKit's instructions. The instruction text itself is never changed, so a
//  persona can add attitude but can't make a direction less clear.
//

import AVFoundation

enum VoicePersona: String, CaseIterable, Identifiable {
    case bossy, sweet, bestie, calm
    var id: String { rawValue }

    var label: String {
        switch self {
        case .bossy: "Bossy"
        case .sweet: "Sweet"
        case .bestie: "Bestie"
        case .calm: "Calm"
        }
    }

    var summary: String {
        switch self {
        case .bossy: "Short, firm, no excuses"
        case .sweet: "Warm and encouraging"
        case .bestie: "Chatty and hyped"
        case .calm: "Clear and classic"
        }
    }

    var symbol: String {
        switch self {
        case .bossy: "megaphone.fill"
        case .sweet: "heart.fill"
        case .bestie: "sparkles"
        case .calm: "leaf.fill"
        }
    }

    // MARK: Voice styling

    /// Accents to try in order; the best installed female voice for the first match wins.
    var preferredLanguages: [String] {
        switch self {
        case .bossy: ["en-GB", "en-US"]
        case .sweet: ["en-US", "en-GB"]
        case .bestie: ["en-IN", "en-US"]
        case .calm: ["en-AU", "en-GB", "en-US"]
        }
    }

    var rate: Float {
        let scale: Float = switch self {
        case .bossy: 1.15
        case .sweet: 0.85
        case .bestie: 1.15
        case .calm: 0.88
        }
        return min(max(AVSpeechUtteranceDefaultSpeechRate * scale, AVSpeechUtteranceMinimumSpeechRate),
                   AVSpeechUtteranceMaximumSpeechRate)
    }

    /// 0.5–2.0; 1 is the voice's natural pitch.
    var pitch: Float {
        switch self {
        case .bossy: 0.8
        case .sweet: 1.35
        case .bestie: 1.2
        case .calm: 0.95
        }
    }

    /// The highest-quality installed female voice for this persona's accents. Falls back to
    /// any female English voice, then the system default for the first accent. Novelty and
    /// Personal Voices are skipped: one sounds like a gag, the other is the user's own voice.
    var voice: AVSpeechSynthesisVoice? {
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.gender == .female
                && !$0.voiceTraits.contains(.isNoveltyVoice)
                && !$0.voiceTraits.contains(.isPersonalVoice)
        }
        func best(_ voices: [AVSpeechSynthesisVoice]) -> AVSpeechSynthesisVoice? {
            voices.max { $0.quality.rawValue < $1.quality.rawValue }
        }
        for language in preferredLanguages {
            if let match = best(candidates.filter { $0.language == language }) { return match }
        }
        return best(candidates.filter { $0.language.hasPrefix("en") })
            ?? AVSpeechSynthesisVoice(language: preferredLanguages.first)
    }

    /// Display name of the installed voice this persona resolves to, e.g. "Karen".
    var voiceName: String? { voice?.name }

    // MARK: Lines

    /// What this persona says for a navigation moment. `distance` is already spoken-formatted.
    func line(for prompt: VoicePrompt) -> String {
        switch prompt {
        case .started(let next, let distance):
            let opener = startLines.randomElement() ?? ""
            guard let next, !next.isEmpty else { return opener }
            return "\(opener) \(upcoming(next, in: distance))"
        case .maneuver(let instruction):
            return now(instruction)
        case .arrived:
            return arrivalLines.randomElement() ?? "You have arrived."
        }
    }

    /// Played when the persona is picked in Settings.
    var previewLine: String {
        "\(startLines[0]) \(upcoming("Turn left onto Main Street", in: "200 meters"))"
    }

    private var startLines: [String] {
        switch self {
        case .bossy: ["Alright, let's go. Keep up.", "Eyes on the road. I've got the directions."]
        case .sweet: ["Okay love, let's go! I'll guide you all the way.", "Ready when you are, sweetie!"]
        case .bestie: ["Okay babe, road trip! Let's go.", "Seatbelt on? Let's slay this drive."]
        case .calm: ["Starting route guidance. Enjoy the drive.", "Let's begin. Take it easy."]
        }
    }

    private var arrivalLines: [String] {
        switch self {
        case .bossy: ["We're here. You're welcome.", "Destination reached. Told you I'd get you here."]
        case .sweet: ["Yay, you made it! So proud of you!", "We're here! You did amazing."]
        case .bestie: ["Okay we're here, go slay!", "And we've arrived. Iconic."]
        case .calm: ["You have arrived. Enjoy.", "You've reached your destination. Take care."]
        }
    }

    /// A maneuver that's coming up, e.g. "In 200 meters, turn left onto Main Street."
    private func upcoming(_ instruction: String, in distance: String?) -> String {
        guard let distance else { return now(instruction) }
        let action = lowercasingFirst(instruction)
        let options: [String] = switch self {
        case .bossy: ["In \(distance), \(action). Don't miss it.", "\(instruction) in \(distance). No excuses."]
        case .sweet: ["In \(distance), \(action), sweetie.", "Okay love, in \(distance), \(action)."]
        case .bestie: ["Babe! In \(distance), \(action). Trust me.", "Okay so in \(distance), \(action)."]
        case .calm: ["In \(distance), \(action).", "In about \(distance), \(action)."]
        }
        return options.randomElement() ?? "In \(distance), \(action)."
    }

    /// A maneuver happening right now.
    private func now(_ instruction: String) -> String {
        let action = lowercasingFirst(instruction)
        let options: [String] = switch self {
        case .bossy: ["\(instruction). Now.", "\(instruction). Go."]
        case .sweet: ["\(instruction), sweetie.", "Now, \(action) for me."]
        case .bestie: ["\(instruction), babe!", "Now! \(instruction)."]
        case .calm: ["\(instruction).", "Now, \(action)."]
        }
        return options.randomElement() ?? instruction
    }

    private func lowercasingFirst(_ text: String) -> String {
        text.prefix(1).lowercased() + text.dropFirst()
    }
}

/// A navigation moment worth speaking. The navigation logic decides when; the persona decides how.
enum VoicePrompt {
    /// Guidance began. `next` is the first real maneuver and `distance` how far away it is.
    case started(next: String?, distance: String?)
    /// The current maneuver, as it happens.
    case maneuver(String)
    case arrived
}
