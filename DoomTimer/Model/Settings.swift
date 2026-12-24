import Foundation
import UIKit

enum SoundMode: String, CaseIterable, Identifiable {
    case beep, voice, ding, haptic, muted
    var id: String { rawValue }

    var title: String {
        switch self {
        case .beep: return "Beep"
        case .voice: return "Voice"
        case .ding: return "Ding"
        case .haptic: return "Haptic"
        case .muted: return "Muted"
        }
    }

    /// Modes this device can use: iPads have no vibration motor, so Haptic isn't offered there.
    static var available: [SoundMode] {
        UIDevice.current.userInterfaceIdiom == .pad ? allCases.filter { $0 != .haptic } : allCases
    }

    /// Whether this mode plays sound, and so keeps the app running in the background between cues.
    var usesAudio: Bool { self != .muted && self != .haptic }

    var blurb: String {
        switch self {
        case .beep: return "Beep, beep, beep, BEEP"
        case .voice: return "“3, 2, 1, go”"
        case .ding: return "Tick, tick, tick, ding!"
        case .haptic: return "Buzzes instead of sounds"
        case .muted: return "Visual only"
        }
    }
}

/// UserDefaults keys, shared by @AppStorage in views and the engine.
enum SettingKey {
    static let sound = "defaultSound"
    /// Stored under its old name (it used to be a 10-second cue) so the user's choice carries over.
    static let fifteenSecondCue = "tenSecondWarning"
    static let halfwayCue = "halfwayCue"
    static let pauseWhenClosed = "pauseWhenClosed"
    static let duckMusic = "duckMusic"
    /// 0...2, where 1 is the default (100%) and 2 is as loud as the cues can go.
    static let cueVolume = "cueVolume"
    /// AVSpeechSynthesisVoice identifier; empty means the best installed voice.
    static let voice = "voiceIdentifier"
}

struct TimerSettings {
    var sound: SoundMode
    var fifteenSecondCue: Bool
    var halfwayCue: Bool
    var pauseWhenClosed: Bool
    var duckMusic: Bool
    var cueVolume: Double
    var voice: String

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            SettingKey.sound: SoundMode.beep.rawValue,
            SettingKey.fifteenSecondCue: false,
            SettingKey.halfwayCue: false,
            SettingKey.pauseWhenClosed: false,
            SettingKey.duckMusic: true,
            SettingKey.cueVolume: 1.0,
            SettingKey.voice: "",
        ])
    }

    static var current: TimerSettings {
        let d = UserDefaults.standard
        return TimerSettings(
            sound: SoundMode(rawValue: d.string(forKey: SettingKey.sound) ?? "") ?? .beep,
            fifteenSecondCue: d.bool(forKey: SettingKey.fifteenSecondCue),
            halfwayCue: d.bool(forKey: SettingKey.halfwayCue),
            pauseWhenClosed: d.bool(forKey: SettingKey.pauseWhenClosed),
            duckMusic: d.bool(forKey: SettingKey.duckMusic),
            cueVolume: d.double(forKey: SettingKey.cueVolume),
            voice: d.string(forKey: SettingKey.voice) ?? "")
    }
}
