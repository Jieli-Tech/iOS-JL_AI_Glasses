//
//  AITranslateDemoTests.swift
//  AITranslateDemoTests
//
//  Created by EzioChan on 2026/7/29.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Testing
import Foundation
@testable import AITranslateDemo

struct AITranslateDemoTests {

    // MARK: - 同声传译 2.0 鉴权连接测试

    /// 测试 AST 服务鉴权 + 建连 + StartSession + SessionStarted
    @Test(.timeLimit(.minutes(2)))
    func testSimulInterpretConnection() async throws {
        let mgr = SimulInterpretMgr()

        let state = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<SimulInterpretMgr.State, Error>) in
            mgr.start(
                sourceLanguage: "zh",
                targetLanguage: "en",
                mode: "s2s",
                onResponse: { _ in },
                onStateChange: { newState in
                    switch newState {
                    case .sessionReady:
                        continuation.resume(returning: newState)
                    case .error(let msg):
                        continuation.resume(throwing: TestError.connectionFailed(msg))
                    default:
                        break
                    }
                }
            )

            DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
                continuation.resume(throwing: TestError.timeout)
            }
        }

        #expect(state == .sessionReady, "预期状态为 sessionReady，实际: \(state)")
        mgr.stop()
    }

    // MARK: - 音频流式传输测试

    /// 发送测试音频，验证能收到原文和译文字幕
    @Test(.timeLimit(.minutes(3)))
    func testSimulInterpretAudioStreaming() async throws {
        let audioPath = "/Volumes/O/AGit/iOS/JL_AI_Glasses/Design/LanhuProject/ast_python/test_audio.wav"
        let chunks = try loadWAVChunks(path: audioPath)
        #expect(!chunks.isEmpty, "音频文件应可读取")

        let mgr = SimulInterpretMgr()
        var receivedSourceText = false
        var receivedTargetText = false

        let state = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<SimulInterpretMgr.State, Error>) in
            mgr.start(
                sourceLanguage: "zh",
                targetLanguage: "en",
                mode: "s2t",
                onResponse: { response in
                    switch response.event {
                    case .sourceSubtitleResponse, .sourceSubtitleEnd:
                        if !response.text.isEmpty { receivedSourceText = true }
                    case .translationSubtitleResponse, .translationSubtitleEnd:
                        if !response.text.isEmpty { receivedTargetText = true }
                    case .sessionFailed:
                        continuation.resume(throwing: TestError.connectionFailed(response.message))
                    default:
                        break
                    }
                },
                onStateChange: { newState in
                    switch newState {
                    case .sessionReady:
                        continuation.resume(returning: newState)
                    case .error(let msg):
                        continuation.resume(throwing: TestError.connectionFailed(msg))
                    default:
                        break
                    }
                }
            )

            DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
                continuation.resume(throwing: TestError.timeout)
            }
        }

        #expect(state == .sessionReady)

        // 发送音频
        for chunk in chunks {
            mgr.sendAudioData(chunk)
            try await Task.sleep(nanoseconds: 100_000_000) // 100ms
        }

        // 等待服务端处理
        try await Task.sleep(nanoseconds: 10_000_000_000)

        #expect(receivedSourceText, "应收到原文字幕")
        #expect(receivedTargetText, "应收到译文字幕")

        mgr.stop()
    }
}

// MARK: - Helpers

enum TestError: Error, CustomStringConvertible {
    case timeout
    case connectionFailed(String)

    var description: String {
        switch self {
        case .timeout: return "测试超时"
        case .connectionFailed(let msg): return "连接失败: \(msg)"
        }
    }
}

/// 读取 WAV 文件，跳过 44 字节头，按 80ms (2560 bytes) 切分
private func loadWAVChunks(path: String) throws -> [Data] {
    let fileData = try Data(contentsOf: URL(fileURLWithPath: path))
    let headerSize = 44
    guard fileData.count > headerSize else {
        throw TestError.connectionFailed("WAV 文件过小")
    }
    let pcmData = fileData.subdata(in: headerSize..<fileData.count)
    let chunkSize = 2560
    var chunks: [Data] = []
    var offset = 0
    while offset < pcmData.count {
        let end = min(offset + chunkSize, pcmData.count)
        chunks.append(pcmData.subdata(in: offset..<end))
        offset = end
    }
    return chunks
}
