//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 转录卡片 — 原文/译文展示
struct TranscriptCard: View {
    let label: String
    let text: String
    let placeholder: String
    var isTarget: Bool = false
    var isError: Bool = false
    var showCursor: Bool = false
    var showCompletionFlash: Bool = false

    @State private var cursorVisible: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
            // Label
            Text(label)
                .font(.system(size: DesignTokens.FontSize.cardLabel, weight: .semibold))
                .foregroundColor(DesignTokens.Colors.muted)
                .textCase(.uppercase)

            // Content
            HStack(alignment: .top, spacing: 0) {
                Text(text.isEmpty ? placeholder : text)
                    .font(.system(size: DesignTokens.FontSize.transcript, weight: .regular))
                    .foregroundColor(textColor)
                    .lineSpacing(4)

                if showCursor && cursorVisible {
                    Text("|")
                        .font(.system(size: DesignTokens.FontSize.transcript, weight: .regular))
                        .foregroundColor(DesignTokens.Colors.accent)
                        .opacity(cursorVisible ? 1 : 0)
                }
            }

            // Error message
            if isError {
                Text("识别失败，轻触麦克风重试")
                    .font(.system(size: DesignTokens.FontSize.hint))
                    .foregroundColor(DesignTokens.Colors.fg)
                    .padding(.top, DesignTokens.Spacing.xs)
            }
        }
        .padding(DesignTokens.Spacing.lg)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .background(cardBackground)
        .overlay(
            // Left accent bar
            Rectangle()
                .fill(barColor)
                .frame(width: 3)
                .cornerRadius(1.5)
                .padding(.vertical, DesignTokens.Spacing.md),
            alignment: .leading
        )
        .cornerRadius(DesignTokens.Radius.small)
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.small)
                .stroke(isError ? DesignTokens.Colors.fg : Color.clear, lineWidth: 1)
        )
        .onAppear {
            startCursorBlink()
        }
        .onChange(of: showCursor) { blink in
            if blink { startCursorBlink() }
        }
    }

    private var textColor: Color {
        if isError {
            return DesignTokens.Colors.muted
        }
        return isTarget ? DesignTokens.Colors.accent : DesignTokens.Colors.fg
    }

    private var barColor: Color {
        if isError {
            return DesignTokens.Colors.fg
        }
        return isTarget ? DesignTokens.Colors.accent : DesignTokens.Colors.border
    }

    private var cardBackground: Color {
        if isError {
            return DesignTokens.Colors.bg
        }
        return DesignTokens.Colors.surface
    }

    private func startCursorBlink() {
        cursorVisible = true
        Timer.scheduledTimer(withTimeInterval: DesignTokens.AnimationDuration.cursorBlink, repeats: true) { timer in
            withAnimation(.easeInOut(duration: 0.1)) {
                cursorVisible.toggle()
            }
        }
    }
}
