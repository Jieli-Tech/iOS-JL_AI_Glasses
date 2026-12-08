//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 模式选择卡片（设置页用）
struct ModeCard: View {
    let mode: TranslationMode
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                // Icon
                Image(modeIconName)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: DesignTokens.IconSize.modeIcon, height: DesignTokens.IconSize.modeIcon)
                    .foregroundColor(isSelected ? DesignTokens.Colors.accent : DesignTokens.Colors.muted)

                // Name
                Text(mode.displayName)
                    .font(.system(size: DesignTokens.FontSize.body, weight: .semibold))
                    .foregroundColor(DesignTokens.Colors.fg)
                    .padding(.top, DesignTokens.Spacing.xs)

                // Description
                Text(mode.description)
                    .font(.system(size: DesignTokens.FontSize.caption))
                    .foregroundColor(DesignTokens.Colors.muted)
                    .lineSpacing(2)
            }
            .padding(DesignTokens.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? DesignTokens.Colors.surface : DesignTokens.Colors.bg)
            .cornerRadius(DesignTokens.Radius.small)
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.small)
                    .stroke(
                        isSelected ? DesignTokens.Colors.accent : DesignTokens.Colors.border,
                        lineWidth: isSelected ? 2 : 1
                    )
            )
            .shadow(
                color: isSelected ? DesignTokens.Colors.accent.opacity(0.25) : Color.clear,
                radius: isSelected ? 4 : 0,
                x: 0, y: 0
            )
        }
        .buttonStyle(PlainButtonStyle())
    }

    private var modeIconName: String {
        switch mode {
        case .machine: return "icon_mode_machine"
        case .voiceV2: return "icon_mode_voice"
        }
    }
}
