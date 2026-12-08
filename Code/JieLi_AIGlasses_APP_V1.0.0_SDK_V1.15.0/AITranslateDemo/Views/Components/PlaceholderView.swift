//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 占位视图（历史 / AI 对话）
struct PlaceholderView: View {
    let iconName: String
    let title: String
    let description: String

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.md) {
            Image(systemName: iconName)
                .font(.system(size: DesignTokens.IconSize.placeholder))
                .foregroundColor(DesignTokens.Colors.border)

            Text(title)
                .font(.system(size: DesignTokens.FontSize.placeholderTitle, weight: .semibold))
                .foregroundColor(DesignTokens.Colors.fg)

            Text(description)
                .font(.system(size: DesignTokens.FontSize.bodySmall))
                .foregroundColor(DesignTokens.Colors.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 240)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
