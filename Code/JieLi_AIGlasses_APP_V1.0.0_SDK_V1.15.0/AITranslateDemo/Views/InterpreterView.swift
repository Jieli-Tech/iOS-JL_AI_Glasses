//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

struct InterpreterView: View {
    @ObservedObject var viewModel: InterpreterViewModel

    var body: some View {
        ScrollView {
            VStack(spacing: DesignTokens.Spacing.lg) {
                LanguageSelector(
                    sourceLanguage: $viewModel.sourceLanguage,
                    targetLanguage: $viewModel.targetLanguage,
                    onSwap: { viewModel.swapLanguages() }
                )

                ModeBadge(mode: viewModel.mode)

                VStack(spacing: DesignTokens.Spacing.md) {
                    TranscriptCard(
                        label: viewModel.sourceCardLabel,
                        text: viewModel.pipelineState == .recording
                            ? viewModel.sourceText : viewModel.definiteSourceText,
                        placeholder: viewModel.sourcePlaceholder,
                        isTarget: false,
                        isError: false,
                        showCursor: viewModel.pipelineState == .recording,
                        showCompletionFlash: false
                    )

                    TranscriptCard(
                        label: viewModel.targetCardLabel,
                        text: viewModel.pipelineState == .recording
                            ? viewModel.targetText : viewModel.definiteTargetText,
                        placeholder: viewModel.targetPlaceholder,
                        isTarget: true,
                        showCursor: viewModel.pipelineState == .recording,
                        showCompletionFlash: false
                    )
                }

                VStack(spacing: DesignTokens.Spacing.xs) {
                    MicButton(
                        isRecording: $viewModel.isRecording,
                        isLoading: viewModel.isLoading,
                        action: { viewModel.toggleRecording() }
                    )

                    Text(viewModel.micHintText)
                        .font(.system(size: DesignTokens.FontSize.hint))
                        .foregroundColor(DesignTokens.Colors.muted)
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.vertical, DesignTokens.Spacing.xl)
        }
        .background(DesignTokens.Colors.bg)
    }
}
