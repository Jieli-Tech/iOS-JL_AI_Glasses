//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 三点加载动画
struct LoadingDots: View {
    @State private var animate = false

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            ForEach(0..<3) { i in
                Circle()
                    .fill(DesignTokens.Colors.accent)
                    .frame(width: 8, height: 8)
                    .scaleEffect(dotScale(for: i))
                    .opacity(dotOpacity(for: i))
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: false)) {
                animate = true
            }
        }
    }

    private func dotScale(for index: Int) -> CGFloat {
        let phase = (Double(index) * 0.2) / 1.4
        let adjusted = animate ? 1.0 : 0.0
        // Simulate keyframe: 0%→40% scale up, 40%→80% scale down, 80%→100% idle
        return animate ? 1.0 : 0.6
    }

    private func dotOpacity(for index: Int) -> Double {
        if !animate { return 0.4 }
        return 1.0
    }
}

/// 带完整脉冲动画的加载点
struct PulsingLoadingDots: View {
    @State private var isAnimating = false

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.sm) {
            ForEach(0..<3) { index in
                Circle()
                    .fill(DesignTokens.Colors.accent)
                    .frame(width: 8, height: 8)
                    .scaleEffect(isAnimating ? 1.0 : 0.6)
                    .opacity(isAnimating ? 1.0 : 0.4)
                    .animation(
                        .easeInOut(duration: 1.4)
                            .repeatForever(autoreverses: true)
                            .delay(Double(index) * 0.2),
                        value: isAnimating
                    )
            }
        }
        .onAppear { isAnimating = true }
    }
}
