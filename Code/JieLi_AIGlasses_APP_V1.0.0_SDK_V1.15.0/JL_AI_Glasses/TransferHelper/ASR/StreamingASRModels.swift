//
//  StreamingASRModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - 领域模型

struct ASRWord {
    let text: String
    let startTimeMs: Int
    let endTimeMs: Int
    let confidence: Double
}

struct ASRUtterance {
    let text: String
    let startTimeMs: Int
    let endTimeMs: Int
    let definite: Bool
    let speaker: String?
    let words: [ASRWord]
}

struct ASRResult {
    let text: String
    let utterances: [ASRUtterance]
    let audioDurationMs: Int
    let isFinal: Bool
}

// MARK: - 服务端响应解析

enum ASRResultParser {

    private struct Payload: Decodable {
        let audioInfo: AudioInfo?
        let result: Result?
        let isLastPackage: Bool?

        enum CodingKeys: String, CodingKey {
            case audioInfo = "audio_info"
            case result
            case isLastPackage = "is_last_package"
        }
    }

    private struct AudioInfo: Decodable {
        let duration: Int?
    }

    private struct Result: Decodable {
        let text: String?
        let utterances: [ServerUtterance]?
    }

    private struct ServerUtterance: Decodable {
        let text: String?
        let startTime: Int?
        let endTime: Int?
        let definite: Bool?
        let speaker: String?
        let speakerId: String?
        let additions: Additions?
        let words: [ServerWord]?

        enum CodingKeys: String, CodingKey {
            case text
            case startTime = "start_time"
            case endTime = "end_time"
            case definite
            case speaker
            case speakerId = "speaker_id"
            case additions
            case words
        }

        var resolvedSpeaker: String? {
            if let additionsSpeaker = additions?.speaker, !additionsSpeaker.isEmpty {
                return additionsSpeaker
            }
            if let additionsSpeakerId = additions?.speakerId, !additionsSpeakerId.isEmpty {
                return additionsSpeakerId
            }
            if let speaker = speaker, !speaker.isEmpty {
                return speaker
            }
            if let speakerId = speakerId, !speakerId.isEmpty {
                return speakerId
            }
            return nil
        }
    }

    private struct Additions: Decodable {
        let speaker: String?
        let speakerId: String?

        enum CodingKeys: String, CodingKey {
            case speaker
            case speakerId = "speaker_id"
        }
    }

    private struct ServerWord: Decodable {
        let text: String?
        let startTime: Int?
        let endTime: Int?
        let conf: Double?

        enum CodingKeys: String, CodingKey {
            case text
            case startTime = "start_time"
            case endTime = "end_time"
            case conf
        }
    }

    /// 解析一条 full server response 的 JSON payload。
    /// `isFinal` 判定优先级：外层帧负包 flag → `is_last_package` 字段 → 是否存在 definite 分句。
    static func parse(data: Data, isFinal: Bool) -> ASRResult? {
        let decoder = JSONDecoder()
        guard let payload = try? decoder.decode(Payload.self, from: data) else {
            return nil
        }

        let text = payload.result?.text ?? ""
        let serverUtterances = payload.result?.utterances ?? []
        let utterances: [ASRUtterance] = serverUtterances.map { u in
            let words: [ASRWord] = (u.words ?? []).compactMap { w in
                guard let text = w.text else { return nil }
                return ASRWord(
                    text: text,
                    startTimeMs: w.startTime ?? 0,
                    endTimeMs: w.endTime ?? 0,
                    confidence: w.conf ?? 0
                )
            }
            return ASRUtterance(
                text: u.text ?? "",
                startTimeMs: u.startTime ?? 0,
                endTimeMs: u.endTime ?? 0,
                definite: u.definite ?? false,
                speaker: u.resolvedSpeaker,
                words: words
            )
        }.sorted { $0.startTimeMs < $1.startTimeMs }

        var final = isFinal
        if payload.isLastPackage == true {
            final = true
        }
        if utterances.contains(where: { $0.definite }) {
            final = true
        }

        return ASRResult(
            text: text,
            utterances: utterances,
            audioDurationMs: payload.audioInfo?.duration ?? 0,
            isFinal: final
        )
    }
}
