//
//  SimulAudioPlayerView.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/29.
//  Copyright  2026 www.zh-jieli.com. All rights reserved.
//

import SwiftUI

/// 同传音频播放器 UI 组件
struct SimulAudioPlayerView: View {
    @StateObject private var player = SimulAudioPlayer()
    let audioFilePath: String
    let accentColor: Color

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.sm) {
            if let error = player.errorMessage {
                Text(error)
                    .font(.system(size: DesignTokens.FontSize.caption))
                    .foregroundColor(.red)
            }

            // Progress slider
            Slider(value: Binding(
                get: { player.progress },
                set: { newValue in player.seek(to: newValue) }
            ))
            .tint(accentColor)
            .disabled(!player.hasAudio)

            // Time labels
            HStack {
                Text(formatTime(player.currentTime))
                Spacer()
                Text(formatTime(player.duration))
            }
            .font(.system(size: DesignTokens.FontSize.caption))
            .foregroundColor(DesignTokens.Colors.muted)

            // Control buttons
            HStack(spacing: DesignTokens.Spacing.xl) {
                Button(action: { player.seek(to: max(0, player.progress - 0.1)) }) {
                    Image(systemName: "gobackward.10")
                        .font(.system(size: 20))
                }
                .disabled(!player.hasAudio)

                Button(action: { player.toggle() }) {
                    Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 40))
                }
                .disabled(!player.hasAudio)

                Button(action: { player.seek(to: min(1, player.progress + 0.1)) }) {
                    Image(systemName: "goforward.10")
                        .font(.system(size: 20))
                }
                .disabled(!player.hasAudio)
            }
            .foregroundColor(accentColor)
        }
        .padding(DesignTokens.Spacing.md)
        .background(DesignTokens.Colors.surface)
        .cornerRadius(DesignTokens.Radius.small)
        .onAppear { player.load(filePath: audioFilePath) }
        .onDisappear { player.reset() }
    }

    private func formatTime(_ interval: TimeInterval) -> String {
        let total = Int(max(0, interval))
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }
}
