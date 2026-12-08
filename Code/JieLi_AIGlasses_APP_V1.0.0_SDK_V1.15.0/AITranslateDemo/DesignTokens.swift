//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

// MARK: - Color Hex Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: UInt64
        switch hex.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: 1
        )
    }
}

/// 设计代币常量 — 从设计稿 CSS :root 提取
enum DesignTokens {
    // MARK: Colors

    enum Colors {
        static let bg = Color(hex: "#FFFFFF")
        static let surface = Color(hex: "#F5F5F5")
        static let fg = Color(hex: "#000000")
        static let muted = Color(hex: "#8C8C8C")
        static let border = Color(hex: "#DBDBDB")
        static let accent = Color(hex: "#0066CC")
        static let accentSecondary = Color(hex: "#2997FF")
    }

    // MARK: Radius

    enum Radius {
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 22
        static let pill: CGFloat = 20
        static let phoneFrame: CGFloat = 40
    }

    // MARK: Spacing

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let xxxl: CGFloat = 32
    }

    // MARK: Font sizes

    enum FontSize {
        static let tabLabel: CGFloat = 10
        static let cardLabel: CGFloat = 11
        static let caption: CGFloat = 12
        static let hint: CGFloat = 13
        static let settingsTitle: CGFloat = 13
        static let bodySmall: CGFloat = 14
        static let statusBar: CGFloat = 14
        static let body: CGFloat = 15
        static let transcript: CGFloat = 16
        static let navTitle: CGFloat = 17
        static let settingsRow: CGFloat = 17
        static let placeholderTitle: CGFloat = 17
        static let langBtn: CGFloat = 18
        static let brandSub: CGFloat = 15
        static let brandName: CGFloat = 28
    }

    // MARK: Icon sizes

    enum IconSize {
        static let tab: CGFloat = 24
        static let mic: CGFloat = 28
        static let settings: CGFloat = 22
        static let swap: CGFloat = 18
        static let back: CGFloat = 20
        static let control: CGFloat = 20
        static let modeIcon: CGFloat = 24
        static let placeholder: CGFloat = 48
        static let appIcon: CGFloat = 96
    }

    // MARK: Animation

    enum AnimationDuration {
        static let pageTransition: Double = 0.35
        static let splashFadeIn: Double = 0.6
        static let micPulse: Double = 1.5
        static let cursorBlink: Double = 1.0
        static let toggleSlide: Double = 0.3
        static let completionFlash: Double = 0.6
        static let modeSwitch: Double = 0.25
    }
}
