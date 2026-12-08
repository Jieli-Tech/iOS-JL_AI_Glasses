//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 模式胶囊标识
struct ModeBadge: View {
    let mode: TranslationMode

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.xs + 2) {
            Circle()
                .fill(DesignTokens.Colors.accent)
                .frame(width: 6, height: 6)
            Text(mode.badgeText)
                .font(.system(size: DesignTokens.FontSize.caption, weight: .medium))
                .foregroundColor(DesignTokens.Colors.muted)
        }
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.vertical, DesignTokens.Spacing.xs)
        .background(
            Capsule()
                .fill(DesignTokens.Colors.surface)
                .overlay(Capsule().stroke(DesignTokens.Colors.border, lineWidth: 1))
        )
    }
}
