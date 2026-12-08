//
//  JLAudioSessionManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/11.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import AVFoundation
import JLLogHelper

final class JLAudioSessionManager {
    static let shared = JLAudioSessionManager()

    private init() {}

    /// 常规模式：允许蓝牙耳机采麦
    func activate() throws {
        let session = AVAudioSession.sharedInstance()
        JLLogManager.logLevel(.DEBUG, content: "[AudioSession] 激活 PlayAndRecord (蓝牙优先)")
        try session.setCategory(.playAndRecord, mode: .default, options: [.allowBluetooth, .defaultToSpeaker])
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        JLLogManager.logLevel(.DEBUG, content: "[AudioSession] ✅ 已激活, sampleRate=\(session.sampleRate)")
    }

    /// A2DP 播报模式：TTS 走系统播放通道，由 iOS 路由到已连接的 A2DP 设备
    func activateForA2DPPlayback() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.allowBluetoothA2DP])
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        let route = session.currentRoute.outputs
            .map { "\($0.portName)[\($0.portType.rawValue)]" }
            .joined(separator: ", ")
        JLLogManager.logLevel(.DEBUG, content: "[AudioSession] 已激活 A2DP Playback route=\(route)")
    }

    /// 同声传译模式：强制使用手机内置麦克风
    func activateForSimulTranslate() throws {
        let session = AVAudioSession.sharedInstance()
        JLLogManager.logLevel(.DEBUG, content: "[AudioSession] 激活 PlayAndRecord (内置麦克风)")
        // 不传 .allowBluetooth，系统不会使用蓝牙耳机麦克风
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        // 显式选择内置麦克风
        if let builtInMic = session.availableInputs?.first(where: { $0.portType == .builtInMic }) {
            try session.setPreferredInput(builtInMic)
            JLLogManager.logLevel(.DEBUG, content: "[AudioSession] ✅ 已切换到内置麦克风")
        }
        JLLogManager.logLevel(.DEBUG, content: "[AudioSession] ✅ 已激活同传模式, sampleRate=\(session.sampleRate)")
    }

    func deactivate() {
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        JLLogManager.logLevel(.DEBUG, content: "[AudioSession] 🔌 已释放")
    }
}
