//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 启动页
struct SplashView: View {
    var onFinish: () -> Void

    @State private var showContent: Bool = false
    @State private var showBottom: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            DesignTokens.Colors.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                // App Icon
                appIcon
                    .padding(.bottom, DesignTokens.Spacing.xxxl)

                // Brand
                brandSection

                Spacer()

                // Bottom area
                bottomSection
            }
            .padding(.horizontal, DesignTokens.Spacing.xl * 2.5)
            .padding(.vertical, 60)
        }
        .onAppear {
            if reduceMotion {
                showContent = true
                showBottom = true
                scheduleTransition()
            } else {
                withAnimation(.easeOut(duration: DesignTokens.AnimationDuration.splashFadeIn)) {
                    showContent = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    withAnimation(.easeOut(duration: DesignTokens.AnimationDuration.splashFadeIn)) {
                        showBottom = true
                    }
                }
                scheduleTransition()
            }
        }
    }

    // MARK: - Subviews

    private var appIcon: some View {
        Image("app_icon")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: DesignTokens.IconSize.appIcon, height: DesignTokens.IconSize.appIcon)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.large))
            .shadow(color: Color.black.opacity(0.08), radius: 20, x: 0, y: 4)
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.large)
                    .stroke(Color.black.opacity(0.04), lineWidth: 1)
            )
            .opacity(showContent ? 1 : 0)
            .offset(y: showContent ? 0 : 12)
    }

    private var brandSection: some View {
        VStack(spacing: DesignTokens.Spacing.sm) {
            Text("AI 同声传译")
                .font(.system(size: DesignTokens.FontSize.brandName, weight: .bold))
                .foregroundColor(DesignTokens.Colors.fg)
                .tracking(1)

            Text("实时语音翻译 · 随时随地")
                .font(.system(size: DesignTokens.FontSize.brandSub))
                .foregroundColor(DesignTokens.Colors.muted)
                .tracking(0.5)
        }
        .opacity(showContent ? 1 : 0)
        .offset(y: showContent ? 0 : 12)
    }

    private var bottomSection: some View {
        VStack(spacing: DesignTokens.Spacing.xl) {
            PulsingLoadingDots()

            Text("版本 1.0.0")
                .font(.system(size: DesignTokens.FontSize.hint))
                .foregroundColor(DesignTokens.Colors.muted)
                .tracking(0.5)
        }
        .opacity(showBottom ? 1 : 0)
        .offset(y: showBottom ? 0 : 12)
    }

    // MARK: - Transition

    private func scheduleTransition() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            onFinish()
        }
    }
}
