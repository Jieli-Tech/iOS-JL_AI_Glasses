//
//  ASTToSpeechBridge.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/29.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// AST 同传响应 → SpeechTranslateResponse 转换桥
///
/// 将 AST 协议的来源/翻译字幕事件映射为 `SpeechTranslateResponse`，
/// 使 `TranslateSubtitleDispatcher` 可以统一处理两类 Manager 的回调。
enum ASTToSpeechBridge {

    /// 将 AST 响应转为 SpeechTranslateResponse
    /// - Returns: nil 表示非字幕事件（如 SessionStarted、TTSResponse 等），不需要分发到字幕 UI
    static func convert(
        _ ast: ASTTranslateResponse,
        sourceLanguage: String,
        targetLanguage: String
    ) -> SpeechTranslateResponse? {
        let sub: Subtitle

        switch ast.event {
        case .sourceSubtitleResponse:
            sub = Subtitle(
                text: ast.text,
                beginTime: Int(ast.startTime),
                endTime: 0,
                definite: false,
                language: sourceLanguage,
                sequence: 0
            )
        case .sourceSubtitleEnd:
            sub = Subtitle(
                text: ast.text,
                beginTime: Int(ast.startTime),
                endTime: Int(ast.endTime),
                definite: true,
                language: sourceLanguage,
                sequence: 0
            )
        case .translationSubtitleResponse:
            sub = Subtitle(
                text: ast.text,
                beginTime: Int(ast.startTime),
                endTime: 0,
                definite: false,
                language: targetLanguage,
                sequence: 0
            )
        case .translationSubtitleEnd:
            sub = Subtitle(
                text: ast.text,
                beginTime: Int(ast.startTime),
                endTime: Int(ast.endTime),
                definite: true,
                language: targetLanguage,
                sequence: 0
            )
        default:
            return nil
        }

        return SpeechTranslateResponse(
            subtitle: sub,
            responseMetaData: ResponseMetaData(
                requestId: ast.sessionId,
                action: "AST",
                version: "v2",
                service: "translate",
                region: "cn-north-1"
            )
        )
    }
}
