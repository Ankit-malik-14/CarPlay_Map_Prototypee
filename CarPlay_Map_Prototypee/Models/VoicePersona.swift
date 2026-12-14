//
//  VoicePersona.swift
//  CarPlay_Map_Prototypee
//
//  Navigation voice personalities. Each one is an installed female system voice
//  (AVSpeechSynthesisVoice) styled with its own rate and pitch, plus its own wording,
//  pauses and stressed words (SSML) around MapKit's instructions. The instruction text itself is never changed, so a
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

    // MARK: Natural voice (Kokoro)

    /// Kokoro voice ID. All four are female English voices from the bundled model.
    var naturalVoiceID: String {
        switch self {
        case .bossy: "bf_emma"
        case .sweet: "af_bella"
        case .bestie: "af_kore"
        case .calm: "af_heart"
        }
    }

    var naturalVoiceName: String {
        switch self {
        case .bossy: "Emma"
        case .sweet: "Bella"
        case .bestie: "Kore"
        case .calm: "Heart"
        }
    }

    /// Playback speed, 1 = as generated. Kept close to 1 so the voice stays natural.
    var naturalRate: Float {
        switch self {
        case .bossy: 1.08
        case .sweet: 0.95
        case .bestie: 1.06
        case .calm: 0.97
        }
    }

    /// Pitch shift in cents (100 = one semitone). Small, or it starts to sound processed.
    var naturalPitchCents: Float {
        switch self {
        case .bossy: -40
        case .sweet: 60
        case .bestie: 40
        case .calm: 0
        }
    }

    // MARK: Lines

    /// What this persona says for a navigation moment, as SSML markup (no <speak> wrapper).
    /// `distance` is already spoken-formatted. MapKit's text is escaped before it goes in.
    func markup(for prompt: VoicePrompt) -> String {
        switch prompt {
        case .started(let next, let distance):
            let opener = startLines.randomElement() ?? ""
            guard let next, !next.isEmpty else { return opener }
            return "\(opener)\(SSML.pause(400))\(upcoming(next, in: distance))"
        case .maneuver(let instruction):
            return now(instruction)
        case .rerouting:
            return reroutingLines.randomElement() ?? "Rerouting."
        case .upcoming(let instruction, let distance):
            return upcoming(instruction, in: distance)
        case .arrived:
            return arrivalLines.randomElement() ?? "You have arrived."
        }
    }

    /// Played when the persona is picked in Settings.
    var previewMarkup: String {
        "\(startLines[0])\(SSML.pause(400))\(upcoming("Turn left onto Main Street", in: "200 meters"))"
    }

    // Short helpers so the lines below stay readable.
    private func p(_ milliseconds: Int) -> String { SSML.pause(milliseconds) }
    private func s(_ text: String) -> String { SSML.stress(text) }

    private var startLines: [String] {
        switch self {
        case .bossy: ["Alright.\(p(300)) Let's go.\(p(200)) \(s("Keep up."))",
                      "Eyes on the road.\(p(300)) I've got the directions."]
        case .sweet: ["Okay love,\(p(250)) let's go!\(p(300)) I'll guide you all the way.",
                      "Ready when you are,\(p(200)) sweetie!"]
        case .bestie: ["Okay babe,\(p(200)) road trip!\(p(300)) Let's go.",
                       "Seatbelt on?\(p(300)) Let's slay this drive."]
        case .calm: ["Starting route guidance.\(p(400)) Enjoy the drive.",
                     "Let's begin.\(p(400)) Take it easy."]
        }
    }

    private var arrivalLines: [String] {
        switch self {
        case .bossy: ["We're here.\(p(400)) You're welcome.",
                      "Destination reached.\(p(300)) Told you I'd get you here."]
        case .sweet: ["Yay,\(p(200)) you made it!\(p(300)) So proud of you!",
                      "We're here!\(p(300)) You did amazing."]
        case .bestie: ["Okay we're here,\(p(250)) go slay!",
                       "And we've arrived.\(p(400)) Iconic."]
        case .calm: ["You have arrived.\(p(400)) Enjoy.",
                     "You've reached your destination.\(p(300)) Take care."]
        }
    }

    private var reroutingLines: [String] {
        switch self {
        case .bossy: ["That wasn't the route.\(p(300)) Finding another."]
        case .sweet: ["No worries, love.\(p(250)) I'm finding a new way."]
        case .bestie: ["Oops, wrong way, babe!\(p(250)) Finding a new route."]
        case .calm: ["Finding a new route."]
        }
    }

    /// A maneuver that's coming up, e.g. "In 200 meters, turn left onto Main Street."
    private func upcoming(_ instruction: String, in distance: String?) -> String {
        guard let distance else { return now(instruction) }
        let full = SSML.escape(instruction)
        let action = SSML.escape(lowercasingFirst(instruction))
        let d = SSML.escape(distance)
        let options: [String] = switch self {
        case .bossy: ["In \(d),\(p(150)) \(action).\(p(300)) \(s("Don't")) miss it.",
                      "\(full) in \(d).\(p(300)) No excuses."]
        case .sweet: ["In \(d),\(p(200)) \(action),\(p(150)) sweetie.",
                      "Okay love,\(p(250)) in \(d),\(p(150)) \(action)."]
        case .bestie: ["\(s("Babe!"))\(p(300)) In \(d),\(p(150)) \(action).\(p(250)) Trust me.",
                       "Okay so,\(p(200)) in \(d),\(p(150)) \(action)."]
        case .calm: ["In \(d),\(p(200)) \(action).",
                     "In about \(d),\(p(200)) \(action)."]
        }
        return options.randomElement() ?? "In \(d), \(action)."
    }

    /// A maneuver happening right now.
    private func now(_ instruction: String) -> String {
        let full = SSML.escape(instruction)
        let action = SSML.escape(lowercasingFirst(instruction))
        let options: [String] = switch self {
        case .bossy: ["\(full).\(p(200)) \(s("Now."))",
                      "\(full).\(p(200)) Go."]
        case .sweet: ["\(full),\(p(150)) sweetie.",
                      "Now,\(p(150)) \(action) for me."]
        case .bestie: ["\(full),\(p(150)) babe!",
                       "\(s("Now!"))\(p(200)) \(full)."]
        case .calm: ["\(full).",
                     "Now,\(p(200)) \(action)."]
        }
        return options.randomElement() ?? full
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
    /// The driver left the route and a new one is being fetched.
    case rerouting
    /// The next maneuver, announced ahead of time: after the previous turn, or on a new route.
    case upcoming(String, distance: String?)
    case arrived
}

/// The small SSML subset the personas use: pauses and stressed words.
enum SSML {
    static func pause(_ milliseconds: Int) -> String {
        "<break time=\"\(milliseconds)ms\"/>"
    }

    static func stress(_ text: String) -> String {
        "<emphasis level=\"strong\">\(escape(text))</emphasis>"
    }

    /// Wraps persona markup into a full SSML document.
    static func document(_ markup: String) -> String {
        "<speak>\(markup)</speak>"
    }

    /// Street names can contain "&" or "<", which would break the markup.
    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    /// The same words without markup, for when the system rejects the SSML.
    static func plainText(_ markup: String) -> String {
        markup.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
}
