//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// AI 对话（占位页）
struct ConversationView: View {
    var body: some View {
        PlaceholderView(
            iconName: "bubble.left.and.bubble.right",
            title: "AI 对话",
            description: "与 AI 助手进行多语种实时对话翻译，支持双向交流"
        )
        .background(DesignTokens.Colors.bg)
    }
}
