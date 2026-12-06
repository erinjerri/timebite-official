import SwiftUI
#if os(macOS)
import AppKit
#elseif canImport(UIKit) && !os(watchOS)
import UIKit
#endif

enum TimeBitePalette {
    // CYRA / TimeBite brand tokens. Pastels carry the dark theme; their
    // deeper siblings preserve contrast on the warm paper light theme.
    static let blue = adaptive((0.12, 0.45, 0.59), (0.66, 0.84, 0.90))
    static let green = adaptive((0.18, 0.48, 0.32), (0.72, 0.85, 0.75))
    static let teal = adaptive((0.11, 0.50, 0.47), (0.65, 0.84, 0.81))
    static let sky = blue
    static let violet = adaptive((0.36, 0.30, 0.60), (0.79, 0.74, 0.91))
    static let gold = adaptive((0.54, 0.43, 0.12), (0.92, 0.85, 0.67))
    static let pink = adaptive((0.70, 0.29, 0.45), (0.91, 0.74, 0.78))
    static let accentFill = teal

    private static func adaptive(_ light: (Double, Double, Double),
                                 _ dark: (Double, Double, Double)) -> Color {
        #if os(macOS)
        return Color(nsColor: NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
        })
        #elseif canImport(UIKit) && !os(watchOS)
        return Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
        })
        #else
        return Color(red: dark.0, green: dark.1, blue: dark.2)
        #endif
    }

    static func background(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.071, green: 0.071, blue: 0.086) // #121216
            : Color(red: 0.98, green: 0.969, blue: 0.949) // #FAF7F2
    }

    static func surface(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.102, green: 0.102, blue: 0.125) // #1A1A20
            : .white
    }

    static func elevatedSurface(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.129, green: 0.129, blue: 0.157) // #212128
            : Color(red: 0.945, green: 0.925, blue: 0.890) // #F1ECE3
    }

    static func primaryText(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? .white
            : Color(red: 0.086, green: 0.086, blue: 0.11)
    }

    static func secondaryText(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 0.776, green: 0.776, blue: 0.80)
            : Color(red: 0.271, green: 0.271, blue: 0.31)
    }

    static func border(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.16)
    }

    static let amRingColor = sky
    static let pmRingColor = violet
    static let totalRingColor = teal
}
