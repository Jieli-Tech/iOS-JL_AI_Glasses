//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 语言选择器 — 源语言 + 交换按钮 + 目标语言
struct LanguageSelector: View {
    @Binding var sourceLanguage: LanguageOption
    @Binding var targetLanguage: LanguageOption
    var onSwap: () -> Void

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            Button(action: {}) {
                Text(sourceLanguage.name)
                    .font(.system(size: DesignTokens.FontSize.langBtn, weight: .semibold))
                    .foregroundColor(DesignTokens.Colors.fg)
            }

            // Swap button
            Button(action: onSwap) {
                Image("icon_swap")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: DesignTokens.IconSize.swap, height: DesignTokens.IconSize.swap)
                    .foregroundColor(DesignTokens.Colors.muted)
                    .padding(DesignTokens.Spacing.xs)
                    .background(
                        Circle()
                            .fill(DesignTokens.Colors.surface)
                            .overlay(Circle().stroke(DesignTokens.Colors.border, lineWidth: 1))
                    )
            }

            Button(action: {}) {
                Text(targetLanguage.name)
                    .font(.system(size: DesignTokens.FontSize.langBtn, weight: .semibold))
                    .foregroundColor(DesignTokens.Colors.fg)
            }
        }
    }
}
