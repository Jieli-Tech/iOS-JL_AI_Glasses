//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 设置页
struct SettingsView: View {
    @Environment(\.presentationMode) var presentationMode
    @StateObject var settingsVM: SettingsViewModel
    @StateObject var interpreterVM: InterpreterViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Mode selection cards
                SettingsSection(title: "翻译模式") {
                    HStack(spacing: DesignTokens.Spacing.md) {
                        ModeCard(
                            mode: .machine,
                            isSelected: settingsVM.mode == .machine,
                            action: {
                                settingsVM.selectMode(.machine)
                                interpreterVM.mode = .machine
                            }
                        )
                        ModeCard(
                            mode: .voiceV2,
                            isSelected: settingsVM.mode == .voiceV2,
                            action: {
                                settingsVM.selectMode(.voiceV2)
                                interpreterVM.mode = .voiceV2
                            }
                        )
                    }
                    .padding(.horizontal, DesignTokens.Spacing.lg)
                    .padding(.bottom, DesignTokens.Spacing.lg)
                }
                .padding(.top, DesignTokens.Spacing.md)

                // V2 options (collapsible)
                if settingsVM.showV2Options {
                    SettingsSection(title: "同传 2.0 选项") {
                        SettingsRow(
                            label: "语音朗读译文",
                            toggleBinding: $settingsVM.voiceEnabled
                        )
                        SettingsRow(
                            label: "显示文字译文",
                            toggleBinding: $settingsVM.textEnabled
                        )
                        SettingsRow(
                            label: "朗读语速",
                            value: settingsVM.speed.rawValue,
                            showChevron: true,
                            onTap: { settingsVM.cycleSpeed() }
                        )
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .padding(.top, DesignTokens.Spacing.md)
                }

                // Language settings
                SettingsSection(title: "语言设置") {
                    SettingsRow(
                        label: "源语言",
                        value: interpreterVM.sourceLanguage.name,
                        showChevron: true
                    )
                    SettingsRow(
                        label: "目标语言",
                        value: interpreterVM.targetLanguage.name,
                        showChevron: true
                    )
                }
                .padding(.top, DesignTokens.Spacing.md)

                // About
                SettingsSection(title: "关于") {
                    SettingsRow(
                        label: "版本",
                        value: "1.0.0 (Demo)"
                    )
                }
                .padding(.top, DesignTokens.Spacing.md)
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
        }
        .background(DesignTokens.Colors.bg)
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle("设置")
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button(action: { presentationMode.wrappedValue.dismiss() }) {
                    Image("icon_back")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: DesignTokens.IconSize.back, height: DesignTokens.IconSize.back)
                        .foregroundColor(DesignTokens.Colors.accent)
                }
            }
        }
    }
}
