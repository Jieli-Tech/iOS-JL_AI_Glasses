//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 主 TabBar 容器
struct MainTabView: View {
    @StateObject private var settingsVM = SettingsViewModel()
    @StateObject private var interpreterVM = InterpreterViewModel()
    @StateObject private var historyVM = HistoryViewModel()
    @State private var selectedTab: Tab = .interpreter
    @State private var showSettings: Bool = false
    @State private var previousTab: Tab = .interpreter

    enum Tab: CaseIterable {
        case interpreter
        case history
        case conversation

        var title: String {
            switch self {
            case .interpreter: return "同声传译"
            case .history: return "翻译历史"
            case .conversation: return "AI 对话"
            }
        }

        var iconName: String {
            switch self {
            case .interpreter: return "icon_tab_interpreter"
            case .history: return "icon_tab_history"
            case .conversation: return "icon_tab_conversation"
            }
        }

        var label: String {
            switch self {
            case .interpreter: return "同传"
            case .history: return "历史"
            case .conversation: return "AI 对话"
            }
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Custom navigation bar
                navBar

                // Content
                ZStack {
                    InterpreterView(viewModel: interpreterVM)
                        .opacity(selectedTab == .interpreter ? 1 : 0)

                    HistoryView()
                        .environmentObject(historyVM)
                        .opacity(selectedTab == .history ? 1 : 0)

                    ConversationView()
                        .opacity(selectedTab == .conversation ? 1 : 0)
                }

                // Tab bar
                tabBar
            }
            .background(DesignTokens.Colors.bg)
            .navigationBarHidden(true)
            .onAppear {
                interpreterVM.settingsViewModel = settingsVM
                interpreterVM.mode = settingsVM.mode
            }
            .background(
                NavigationLink(
                    destination: SettingsView(settingsVM: settingsVM, interpreterVM: interpreterVM),
                    isActive: $showSettings,
                    label: { EmptyView() }
                )
            )
        }
        .navigationViewStyle(.stack)
    }

    // MARK: - Navigation Bar

    private var navBar: some View {
        ZStack {
            Text(selectedTab.title)
                .font(.system(size: DesignTokens.FontSize.navTitle, weight: .semibold))
                .foregroundColor(DesignTokens.Colors.fg)

            HStack {
                // Back button (non-main tabs)
                if selectedTab != .interpreter {
                    Button(action: { selectedTab = .interpreter }) {
                        Image("icon_back")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: DesignTokens.IconSize.back, height: DesignTokens.IconSize.back)
                            .foregroundColor(DesignTokens.Colors.accent)
                    }
                    .padding(.leading, DesignTokens.Spacing.lg)
                }

                Spacer()

                // Settings button (only on interpreter tab)
                if selectedTab == .interpreter {
                    Button(action: { showSettings = true }) {
                        Image("icon_settings")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: DesignTokens.IconSize.settings, height: DesignTokens.IconSize.settings)
                            .foregroundColor(DesignTokens.Colors.accent)
                    }
                    .padding(.trailing, DesignTokens.Spacing.lg)
                }
            }
        }
        .frame(height: 44)
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .background(DesignTokens.Colors.bg)
    }

    // MARK: - Tab Bar

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases, id: \.self) { tab in
                Button(action: { selectedTab = tab }) {
                    VStack(spacing: DesignTokens.Spacing.xs) {
                        Image(tab.iconName)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: DesignTokens.IconSize.tab, height: DesignTokens.IconSize.tab)
                        Text(tab.label)
                            .font(.system(size: DesignTokens.FontSize.tabLabel, weight: .medium))
                    }
                    .foregroundColor(selectedTab == tab ? DesignTokens.Colors.accent : DesignTokens.Colors.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DesignTokens.Spacing.xs)
                }
            }
        }
        .padding(.top, DesignTokens.Spacing.sm)
        .background(DesignTokens.Colors.surface)
        .overlay(
            Rectangle()
                .fill(DesignTokens.Colors.border)
                .frame(height: 1),
            alignment: .top
        )
    }
}
