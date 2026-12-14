import SwiftUI
import UIKit

/// Shared semantic colours.
///
/// The `*Text` colours meet WCAG AA in normal contrast and use a stronger
/// palette when Increase Contrast is on. Use them for labels.
enum SmashColor {
    enum Token: Sendable {
        case winText, lossText, warningText, infoText, partnerText
    }

    typealias RGB = (Int, Int, Int)

    static let winText = color(.winText)
    static let lossText = color(.lossText)
    static let warningText = color(.warningText)
    static let infoText = color(.infoText)
    static let partnerText = color(.partnerText)

    /// Training is consistently blue everywhere (chart, chips, form, logger tile).
    static let training = infoText
    /// Gym is consistently orange everywhere (chart, chips, form, logger tile).
    static let gym = warningText

    nonisolated static func resolved(
        _ token: Token,
        style: UIUserInterfaceStyle,
        contrast: UIAccessibilityContrast
    ) -> RGB {
        let palette = Self.palette(for: token)
        let highContrast = contrast == .high
        if style == .dark {
            return highContrast ? palette.highDark : palette.dark
        }
        return highContrast ? palette.highLight : palette.light
    }

    private nonisolated static func palette(
        for token: Token
    ) -> (light: RGB, dark: RGB, highLight: RGB, highDark: RGB) {
        switch token {
        case .winText:
            return (
                light: (0x1B, 0x7F, 0x3B), dark: (0x30, 0xD1, 0x58),
                highLight: (0x12, 0x52, 0x26), highDark: (0x7B, 0xF2, 0x9B)
            )
        case .lossText:
            return (
                light: (0xC0, 0x27, 0x1E), dark: (0xFF, 0x45, 0x3A),
                highLight: (0x82, 0x16, 0x10), highDark: (0xFF, 0x7B, 0x73)
            )
        case .warningText:
            return (
                light: (0xB2, 0x5E, 0x00), dark: (0xFF, 0x9F, 0x0A),
                highLight: (0x70, 0x39, 0x00), highDark: (0xFF, 0xC2, 0x66)
            )
        case .infoText:
            return (
                light: (0x00, 0x56, 0xCC), dark: (0x0A, 0x84, 0xFF),
                highLight: (0x00, 0x38, 0x8A), highDark: (0x6B, 0xB4, 0xFF)
            )
        case .partnerText:
            return (
                light: (0x6A, 0x1B, 0x9A), dark: (0xC7, 0x7B, 0xFF),
                highLight: (0x42, 0x0E, 0x66), highDark: (0xE4, 0xB8, 0xFF)
            )
        }
    }

    private nonisolated static func color(_ token: Token) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = resolved(
                token,
                style: traits.userInterfaceStyle,
                contrast: traits.accessibilityContrast
            )
            return UIColor(red: CGFloat(rgb.0) / 255,
                           green: CGFloat(rgb.1) / 255,
                           blue: CGFloat(rgb.2) / 255,
                           alpha: 1)
        })
    }
}

/// One corner-radius system. All call sites should use `.continuous` corners.
enum SmashRadius {
    static let card: CGFloat = 16
    static let tile: CGFloat = 14
    static let chip: CGFloat = 12
}
