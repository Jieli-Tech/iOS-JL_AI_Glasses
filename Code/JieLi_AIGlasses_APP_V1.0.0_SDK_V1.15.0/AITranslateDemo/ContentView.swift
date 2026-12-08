//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import SwiftUI

/// 根视图 — Splash → Main 状态切换
struct ContentView: View {
    @State private var showSplash = true

    var body: some View {
        ZStack {
            MainTabView()

            if showSplash {
                SplashView(onFinish: { showSplash = false })
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeOut(duration: 0.35), value: showSplash)
    }
}

