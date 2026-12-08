//
//  ChatTTSService.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RxSwift

/// TTS 输出块
struct ChatTTSChunk {

    enum Kind {
        /// 句子合成开始
        case sentenceStart
        /// 音频帧（PCM）
        case audio(Data)
        /// 句子合成结束
        case sentenceEnd
        /// 一次合成完成
        case finished(statusCode: Int, message: String)
        /// 合成失败
        case failed(message: String)
    }

    let kind: Kind
}

/// TTS 合成服务抽象
protocol ChatTTSService {

    /// 合成一段文本，流式输出音频
    func synthesize(text: String, config: ChatConfig.TTS) -> Observable<ChatTTSChunk>

    /// 取消当前合成
    func cancelCurrent()

    /// 关闭连接（会话结束）
    func close()
}
