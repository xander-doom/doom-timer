import SwiftUI

/// OLED dark palette. Work is red everywhere: timer ring, labels, timelines, Live Activity.
enum PhasePalette {
    static func color(_ raw: String) -> Color {
        switch raw {
        case "work": return Color(hex: 0xEF4444)
        case "rest": return Color(hex: 0x3B82F6)
        case "setBreak": return Color(hex: 0xA855F7)
        case "switchSides": return Color(hex: 0x22C55E)
        case "warmup": return Color(hex: 0xF59E0B)
        case "cooldown": return Color(hex: 0x14B8A6)
        default: return .white
        }
    }

    static let past = Color(hex: 0x27272A)
    static let track = Color(hex: 0x161616)
    static let muted = Color(hex: 0xA1A1AA)
    static let faint = Color(hex: 0x8B8B94)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}
