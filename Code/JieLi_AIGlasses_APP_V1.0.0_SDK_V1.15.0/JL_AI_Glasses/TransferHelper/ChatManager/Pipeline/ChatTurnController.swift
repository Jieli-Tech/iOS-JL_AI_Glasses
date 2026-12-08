//
//  ChatTurnController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

/// 单轮生命周期控制器：生成/校验 turn token，统一取消本轮 ASR/LLM/TTS/文件传输
final class ChatTurnController {

    /// 当前活跃 token（被打断后为 nil）
    private(set) var currentToken: ChatTurnToken?

    /// 当前设备会话 ID
    private(set) var currentSessionId: UInt8?

    /// generation 自增（每次新语音/新会话递增）
    private var generation = 0

    /// 本轮注册的通用可取消资源（LLM 请求等）
    private var registeredCancellables: [ChatCancellable] = []
    /// 本轮 ASR 取消句柄
    private var asrCancelHandler: (() -> Void)?
    /// 本轮 TTS 取消句柄
    private var ttsCancelHandler: (() -> Void)?
    /// 本轮文件传输取消句柄
    private var fileCancelHandler: (() -> Void)?

    // MARK: - 新一轮

    /// 开启新的一轮，返回本轮 token
    @discardableResult
    func beginTurn(deviceSessionId: UInt8?) -> ChatTurnToken {
        generation += 1
        let token = ChatTurnToken(
            id: UUID(),
            generation: generation,
            deviceSessionId: deviceSessionId
        )
        currentToken = token
        currentSessionId = deviceSessionId
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTurn] 开始新轮 generation=\(generation) sessionId=\(deviceSessionId.map(String.init) ?? "nil")")
        return token
    }

    // MARK: - 注册取消资源

    /// 注册通用可取消资源（LLM 流式请求）
    func register(_ cancellable: ChatCancellable) {
        registeredCancellables.append(cancellable)
    }

    /// 注册 ASR 取消句柄
    func registerASRCancel(_ handler: @escaping () -> Void) {
        asrCancelHandler = handler
    }

    /// 注册 TTS 取消句柄
    func registerTTSCancel(_ handler: @escaping () -> Void) {
        ttsCancelHandler = handler
    }

    /// 注册文件传输取消句柄
    func registerFileCancel(_ handler: @escaping () -> Void) {
        fileCancelHandler = handler
    }

    // MARK: - 打断

    /// 取消当前活跃轮：取消 ASR/LLM/TTS/文件传输并清空 token
    func cancelActiveTurn() {
        guard currentToken != nil else {
            return
        }
        registeredCancellables.forEach { $0.cancel() }
        registeredCancellables.removeAll()
        asrCancelHandler?()
        asrCancelHandler = nil
        ttsCancelHandler?()
        ttsCancelHandler = nil
        fileCancelHandler?()
        fileCancelHandler = nil
        currentToken = nil
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTurn] 已打断当前轮 generation=\(generation)")
    }

    // MARK: - Session ID 同步

    /// 设备 Session ID 变化：打断旧应答并开启新轮
    @discardableResult
    func handleSessionChanged(to sessionId: UInt8) -> ChatTurnToken {
        cancelActiveTurn()
        return beginTurn(deviceSessionId: sessionId)
    }

    /// 校验 token 是否仍有效（提交 assistant 前必须通过）
    func isTokenValid(_ token: ChatTurnToken, deviceSessionId: UInt8?) -> Bool {
        guard let current = currentToken else {
            return false
        }
        if token.generation != current.generation {
            return false
        }
        if token.deviceSessionId != current.deviceSessionId {
            return false
        }
        if let expectedSessionId = current.deviceSessionId, expectedSessionId != deviceSessionId {
            return false
        }
        return true
    }

    // MARK: - 复位

    /// 会话结束/断连复位
    func reset() {
        cancelActiveTurn()
        generation = 0
        currentSessionId = nil
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTurn] 已复位")
    }
}
