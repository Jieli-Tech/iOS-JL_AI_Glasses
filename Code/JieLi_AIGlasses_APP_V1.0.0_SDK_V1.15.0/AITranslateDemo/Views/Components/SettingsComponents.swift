//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 设置分组容器
struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            Text(title)
                .font(.system(size: DesignTokens.FontSize.settingsTitle))
                .foregroundColor(DesignTokens.Colors.muted)
                .textCase(.uppercase)
                .padding(.horizontal, DesignTokens.Spacing.lg)

            VStack(spacing: 0) {
                content()
            }
            .background(DesignTokens.Colors.bg)
            .cornerRadius(DesignTokens.Radius.small)
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.small)
                    .stroke(DesignTokens.Colors.border, lineWidth: 1)
            )
        }
    }
}

/// 设置行 — 各种 trailing 样式
struct SettingsRow: View {
    let label: String
    var value: String? = nil
    var showChevron: Bool = false
    var toggleBinding: Binding<Bool>? = nil
    var onTap: (() -> Void)? = nil

    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: DesignTokens.FontSize.settingsRow))
                .foregroundColor(DesignTokens.Colors.fg)

            Spacer()

            if let binding = toggleBinding {
                Toggle("", isOn: binding)
                    .labelsHidden()
                    .tint(DesignTokens.Colors.accent)
            } else if let value = value {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    Text(value)
                        .font(.system(size: DesignTokens.FontSize.settingsRow))
                        .foregroundColor(DesignTokens.Colors.muted)
                    if showChevron {
                        Image("icon_chevron")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 12, height: 12)
                            .foregroundColor(DesignTokens.Colors.border)
                    }
                }
            } else if showChevron {
                Image("icon_chevron")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 12, height: 12)
                    .foregroundColor(DesignTokens.Colors.border)
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .onTapGesture {
            onTap?()
        }
        .background(Divider(), alignment: .bottom)
    }
}
