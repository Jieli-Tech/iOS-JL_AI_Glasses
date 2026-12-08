//
//  StreamingASRConfig.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - 端点

/// 单向流式语音识别端点（流式输入，整句返回，准确率高于双向流式）
enum ASREndpoint: String {
    case bigmodelNoStream = "https://openspeech.bytedance.com/api/v3/sauc/bigmodel_nostream"

    var wsURL: String {
        rawValue.replacingOccurrences(of: "https://", with: "wss://")
    }
}

// MARK: - 结果返回方式

enum ASRResultType: String {
    case full
    case single
}

// MARK: - 发送节流

enum ASRPaceMode {
    case realtime   // 200ms 音频按 200ms 间隔匀速发送（默认）
    case fast       // 尽快发送（可能触发限流，暂不开放）
}

// MARK: - 流式识别配置

struct StreamingASRConfig {

    // 音频（本地统一解码为 PCM）
    var format: String = "pcm"
    var sampleRate: Int = 16000
    var bits: Int = 16
    var channels: Int = 1
    var language: String = "zh-CN"

    // 识别
    var enableITN: Bool = true
    var enablePunc: Bool = true
    var enableDDC: Bool = true
    var resultType: ASRResultType = .full
    var showUtterances: Bool = true

    // 说话人分离
    var enableSpeakerInfo: Bool = true
    var ssdVersion: String = "200"
    var enableNonstream: Bool = true

    // 年龄检测
    var enableAgeDetection: Bool = true

    // 判停 / 分句
    var endWindowSize: Int = 300
    var forceToSpeechTime: Int = 1000
    var vadSegmentDuration: Int = 3000

    // 热词 / 上下文
    var hotwords: [String] = []

    // 端点
    var endpoint: ASREndpoint = .bigmodelNoStream

    // 节流
    var chunkMilliseconds: Int = 200
    /// 发送间隔（ms）。流式 ASR 需接近实时（1 倍速）推送，否则静音被压缩导致 VAD 分句不足。
    var sendIntervalMilliseconds: Int = 200
    var paceMode: ASRPaceMode = .realtime

    // MARK: - 预设

    /// 仅转写 + 说话人分离推荐预设（单向流式 bigmodel_nostream，2.0 资源，本地文件快速发送）
    static let speakerSeparationPreset = StreamingASRConfig(
        enableITN: true,
        enablePunc: true,
        enableDDC: true,
        resultType: .full,
        showUtterances: true,
        enableSpeakerInfo: true,
        ssdVersion: "200",
        enableNonstream: true,
        enableAgeDetection: true,
        endWindowSize: 300,
        forceToSpeechTime: 1000,
        vadSegmentDuration: 3000,
        endpoint: .bigmodelNoStream,
        sendIntervalMilliseconds: 66,
        paceMode: .fast
    )

    /// 普通转写预设（单向流式，不开启说话人分离，本地文件快速发送）
    static let `default` = StreamingASRConfig(
        enableITN: true,
        enablePunc: true,
        enableDDC: true,
        resultType: .full,
        showUtterances: true,
        enableSpeakerInfo: false,
        ssdVersion: "200",
        enableNonstream: true,
        enableAgeDetection: true,
        endpoint: .bigmodelNoStream,
        sendIntervalMilliseconds: 66,
        paceMode: .fast
    )
}
