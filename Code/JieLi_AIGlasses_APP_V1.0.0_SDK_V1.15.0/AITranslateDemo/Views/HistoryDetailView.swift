
//
//  HistoryDetailView.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/29.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import SwiftUI

/// 翻译历史回顾页面（只读）
///
/// 展示单条翻译记录的原文 / 译文一一对应，不提供任何编辑或修改功能。
struct HistoryDetailView: View {
    let record: TranslationRecord

    var body: some View {
        ScrollView {
            VStack(spacing: DesignTokens.Spacing.lg) {
                // MARK: 元信息头部
                metaHeader

                // MARK: 原文卡片
                textCard(
                    title: extras.sourceLanguageName ?? extras.sourceLanguage ?? "原文",
                    text: record.sourceText,
                    isTarget: false
                )

                // MARK: 音频播放器
                audioPlayerSection

                // MARK: 分隔
                arrowDivider

                // MARK: 译文卡片
                textCard(
                    title: extras.targetLanguageName ?? extras.targetLanguage ?? "译文",
                    text: record.targetText,
                    isTarget: true
                )
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, DesignTokens.Spacing.xl)
        }
        .background(DesignTokens.Colors.bg)
        .navigationTitle("翻译记录")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 元信息

    private var metaHeader: some View {
        VStack(spacing: DesignTokens.Spacing.sm) {
            // 语言方向 + 模式标签
            HStack(spacing: DesignTokens.Spacing.sm) {
                Text(record.languageDirection)
                    .font(.system(size: DesignTokens.FontSize.body, weight: .semibold))
                    .foregroundColor(DesignTokens.Colors.fg)

                if !record.modeDisplayName.isEmpty {
                    Text(record.modeDisplayName)
                        .font(.system(size: DesignTokens.FontSize.caption, weight: .medium))
                        .foregroundColor(DesignTokens.Colors.accent)
                        .padding(.horizontal, DesignTokens.Spacing.sm)
                        .padding(.vertical, DesignTokens.Spacing.xs)
                        .background(DesignTokens.Colors.accent.opacity(0.1))
                        .cornerRadius(DesignTokens.Radius.pill)
                }
            }

            // 时间
            Text(record.formattedDate)
                .font(.system(size: DesignTokens.FontSize.hint))
                .foregroundColor(DesignTokens.Colors.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DesignTokens.Spacing.sm)
    }

    // MARK: - 文本卡片

    private func textCard(title: String, text: String, isTarget: Bool) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            // 标签
            Text(title.uppercased())
                .font(.system(size: DesignTokens.FontSize.cardLabel, weight: .semibold))
                .foregroundColor(DesignTokens.Colors.muted)

            // 文本
            Text(text)
                .font(.system(size: DesignTokens.FontSize.transcript, weight: .regular))
                .foregroundColor(isTarget ? DesignTokens.Colors.accent : DesignTokens.Colors.fg)
                .lineSpacing(6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DesignTokens.Colors.surface)
        .overlay(
            Rectangle()
                .fill(isTarget ? DesignTokens.Colors.accent : DesignTokens.Colors.border)
                .frame(width: 3)
                .cornerRadius(1.5)
                .padding(.vertical, DesignTokens.Spacing.md),
            alignment: .leading
        )
        .cornerRadius(DesignTokens.Radius.small)
    }

    // MARK: - 音频播放器

    private var audioPlayerSection: some View {
        if let path = extras.audioFilePath,
           !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            return AnyView(
                SimulAudioPlayerView(
                    audioFilePath: path,
                    accentColor: DesignTokens.Colors.accent
                )
                .padding(.top, DesignTokens.Spacing.md)
            )
        }
        return AnyView(EmptyView())
    }

    // MARK: - 分隔箭头

    private var arrowDivider: some View {
        VStack(spacing: DesignTokens.Spacing.xs) {
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 14))
                .foregroundColor(DesignTokens.Colors.border)

            Rectangle()
                .fill(DesignTokens.Colors.border)
                .frame(height: 1)
        }
        .padding(.horizontal, DesignTokens.Spacing.xxxl)
    }

    // MARK: - Convenience

    private var extras: TranslationExtras { record.extras }
}

#if DEBUG
struct HistoryDetailView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            HistoryDetailView(
                record: TranslationRecord(
                    id: 1,
                    sourceText: "你好，今天天气怎么样？",
                    targetText: "Hello, how is the weather today?",
                    createdAt: Date().timeIntervalSince1970,
                    extras: TranslationExtras(
                        sourceLanguage: "zh",
                        targetLanguage: "en",
                        sourceLanguageName: "中文（简体）",
                        targetLanguageName: "English",
                        translationMode: "machine"
                    )
                )
            )
        }
    }
}
#endif
