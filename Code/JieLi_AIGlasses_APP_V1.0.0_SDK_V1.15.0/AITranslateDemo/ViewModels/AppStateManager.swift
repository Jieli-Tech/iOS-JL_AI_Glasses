//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI
import Combine

/// 全局应用状态管理
class AppStateManager: ObservableObject {
    @Published var showSplash: Bool = true

    func finishSplash() {
        withAnimation(.easeOut(duration: 0.3)) {
            showSplash = false
        }
    }
}
