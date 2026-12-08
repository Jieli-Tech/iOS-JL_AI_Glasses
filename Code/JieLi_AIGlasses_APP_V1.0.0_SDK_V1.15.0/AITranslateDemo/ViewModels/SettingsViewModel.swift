//
//  SettingsViewModel.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import SwiftUI
import Combine

extension Notification.Name {
    /// 同传 2.0 语音模式变更通知（s2s ↔ s2t）
    static let simulVoiceModeDidChange = Notification.Name("simulVoiceModeDidChange")
}

class SettingsViewModel: ObservableObject {
    @Published var mode: TranslationMode = .machine {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: "settings_translation_mode")
            if mode == .machine {
                showV2Options = false
            }
        }
    }

    /// 语音朗读译文 → s2s；关闭 → s2t
    @Published var voiceEnabled: Bool = true {
        didSet {
            UserDefaults.standard.set(voiceEnabled, forKey: "settings_voice_enabled")
            // 互斥：textEnabled 始终与 voiceEnabled 相反
            if textEnabled == voiceEnabled {
                textEnabled = !voiceEnabled
            }
            notifyVoiceModeChange()
        }
    }

    /// 显示文字译文 → s2t；关闭 → s2s（与 voiceEnabled 互斥）
    @Published var textEnabled: Bool = false {
        didSet {
            UserDefaults.standard.set(textEnabled, forKey: "settings_text_enabled")
            // 互斥：voiceEnabled 始终与 textEnabled 相反
            if voiceEnabled == textEnabled {
                voiceEnabled = !textEnabled
            }
            notifyVoiceModeChange()
        }
    }

    @Published var speed: SpeechSpeed = .normal {
        didSet {
            UserDefaults.standard.set(speed.rawValue, forKey: "settings_speed")
        }
    }
    @Published var showV2Options: Bool = false

    init() {
        loadSettings()
    }

    func selectMode(_ newMode: TranslationMode) {
        withAnimation(.easeOut(duration: DesignTokens.AnimationDuration.modeSwitch)) {
            mode = newMode
            showV2Options = (newMode == .voiceV2)
        }
    }

    func cycleSpeed() {
        let all = SpeechSpeed.allCases
        guard let idx = all.firstIndex(of: speed) else { return }
        speed = all[(idx + 1) % all.count]
    }

    // MARK: - Private

    private func loadSettings() {
        if let saved = UserDefaults.standard.string(forKey: "settings_translation_mode") {
            mode = TranslationMode(rawValue: saved) ?? .machine
        }
        // 默认 s2s：voiceEnabled=true, textEnabled=false
        voiceEnabled = UserDefaults.standard.object(forKey: "settings_voice_enabled") as? Bool ?? true
        // 确保互斥：如果持久化值冲突，以 voiceEnabled 为准
        let savedText = UserDefaults.standard.object(forKey: "settings_text_enabled") as? Bool
        textEnabled = savedText ?? false
        if voiceEnabled == textEnabled {
            textEnabled = !voiceEnabled
        }
        speed = UserDefaults.standard.string(forKey: "settings_speed")
            .flatMap(SpeechSpeed.init(rawValue:)) ?? .normal
        showV2Options = (mode == .voiceV2)
    }

    private func notifyVoiceModeChange() {
        NotificationCenter.default.post(name: .simulVoiceModeDidChange, object: nil)
    }
}
