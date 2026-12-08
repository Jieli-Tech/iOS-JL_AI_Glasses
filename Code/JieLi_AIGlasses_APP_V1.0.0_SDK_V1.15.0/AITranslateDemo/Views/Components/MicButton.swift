//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 麦克风按钮 — 含录音脉冲环动画 + loading spinner
struct MicButton: View {
    @Binding var isRecording: Bool
    var isLoading: Bool = false
    var action: () -> Void

    @State private var pulseScale: CGFloat = 1.0
    @State private var pulseOpacity: Double = 0.6

    private let size: CGFloat = 64
    private let iconSize: CGFloat = DesignTokens.IconSize.mic

    var body: some View {
        Button(action: action) {
            ZStack {
                // Pulse ring (recording state)
                if isRecording {
                    Circle()
                        .stroke(DesignTokens.Colors.accent, lineWidth: 2)
                        .frame(width: size + 8, height: size + 8)
                        .scaleEffect(pulseScale)
                        .opacity(pulseOpacity)
                }

                // Background circle
                Circle()
                    .fill(isRecording ? DesignTokens.Colors.accent : DesignTokens.Colors.fg)
                    .frame(width: size, height: size)

                // Icon or spinner
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: DesignTokens.Colors.bg))
                        .scaleEffect(1.2)
                } else {
                    Image("icon_mic")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: iconSize, height: iconSize)
                        .foregroundColor(DesignTokens.Colors.bg)
                }
            }
        }
        .disabled(isLoading)
        .opacity(isLoading ? 0.4 : 1.0)
        .scaleEffect(isRecording ? 0.95 : 1.0)
        .animation(.easeOut(duration: 0.15), value: isRecording)
        .onChange(of: isRecording) { recording in
            if recording {
                startPulseAnimation()
            } else {
                stopPulseAnimation()
            }
        }
    }

    private func startPulseAnimation() {
        withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: false)) {
            pulseScale = 1.4
            pulseOpacity = 0.0
        }
    }

    private func stopPulseAnimation() {
        withAnimation(.easeOut(duration: 0.2)) {
            pulseScale = 1.0
            pulseOpacity = 0.6
        }
    }
}
