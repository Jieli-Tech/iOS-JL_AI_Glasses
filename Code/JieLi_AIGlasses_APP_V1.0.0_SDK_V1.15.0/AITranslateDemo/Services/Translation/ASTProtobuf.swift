//
//  ASTProtobuf.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/29.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import os.log

// MARK: - Event Type Enum

enum ASTEvent: Int32 {
    case none = 0
    case startConnection = 1
    case finishConnection = 2
    case connectionStarted = 50
    case connectionFailed = 51
    case connectionFinished = 52
    case startSession = 100
    case finishSession = 102
    case sessionStarted = 150
    case sessionFinished = 152
    case sessionFailed = 153
    case usageResponse = 154
    case taskRequest = 200
    case ttsSentenceStart = 350
    case ttsSentenceEnd = 351
    case ttsResponse = 352
    case sourceSubtitleStart = 650
    case sourceSubtitleResponse = 651
    case sourceSubtitleEnd = 652
    case translationSubtitleStart = 653
    case translationSubtitleResponse = 654
    case translationSubtitleEnd = 655
}

// MARK: - TranslateResponse (Decoded)

struct ASTTranslateResponse {
    var event: ASTEvent
    var sessionId: String = ""
    var statusCode: Int32 = 0
    var message: String = ""
    var data: Data = Data()
    var text: String = ""
    var startTime: Int32 = 0
    var endTime: Int32 = 0
    var spkChg: Bool = false
    var mutedDurationMs: Int32 = 0
}

// MARK: - Minimal Protobuf Encoder / Decoder

enum ASTProtobuf {

    private static let wireVarint: UInt8 = 0
    private static let wireLengthDelimited: UInt8 = 2

    // MARK: - Varint

    static func encodeVarint(_ value: UInt64) -> Data {
        var v = value
        var result = Data()
        repeat {
            var b = UInt8(v & 0x7F)
            v >>= 7
            if v != 0 { b |= 0x80 }
            result.append(b)
        } while v != 0
        return result
    }

    static func readVarint(from data: Data, offset: inout Int) -> UInt64? {
        var result: UInt64 = 0
        var shift: UInt = 0
        while offset < data.count {
            let b = data[offset]
            offset += 1
            result |= UInt64(b & 0x7F) << shift
            if (b & 0x80) == 0 { return result }
            shift += 7
            if shift >= 64 { return nil }
        }
        return nil
    }

    // MARK: - Field encoding

    static func encodeTag(_ fieldNumber: Int, _ wireType: UInt8) -> Data {
        encodeVarint((UInt64(fieldNumber) << 3) | UInt64(wireType))
    }

    static func encodeString(_ fieldNumber: Int, _ value: String) -> Data {
        guard let utf8 = value.data(using: .utf8) else { return Data() }
        return encodeTag(fieldNumber, wireLengthDelimited) + encodeVarint(UInt64(utf8.count)) + utf8
    }

    static func encodeInt32(_ fieldNumber: Int, _ value: Int32) -> Data {
        encodeTag(fieldNumber, wireVarint) + encodeVarint(UInt64(bitPattern: Int64(value)))
    }

    static func encodeBool(_ fieldNumber: Int, _ value: Bool) -> Data {
        encodeTag(fieldNumber, wireVarint) + encodeVarint(value ? 1 : 0)
    }

    static func encodeBytes(_ fieldNumber: Int, _ data: Data) -> Data {
        encodeTag(fieldNumber, wireLengthDelimited) + encodeVarint(UInt64(data.count)) + data
    }

    static func encodeMessage(_ fieldNumber: Int, _ data: Data) -> Data {
        encodeTag(fieldNumber, wireLengthDelimited) + encodeVarint(UInt64(data.count)) + data
    }

    // MARK: - Message Decoding

    static func decodeMessage(_ data: Data, handler: (_ fieldNumber: Int, _ wireType: UInt8, _ valueData: Data, _ offset: inout Int) -> Void) {
        var offset = 0
        while offset < data.count {
            guard let tag = readVarint(from: data, offset: &offset) else { break }
            let fieldNumber = Int(tag >> 3)
            let wireType = UInt8(tag & 0x07)

            switch wireType {
            case wireVarint:
                let valueStart = offset
                _ = readVarint(from: data, offset: &offset)
                let valueData = data.subdata(in: valueStart..<offset)
                handler(fieldNumber, wireType, valueData, &offset)
            case wireLengthDelimited:
                guard let length = readVarint(from: data, offset: &offset) else { return }
                let end = offset + Int(length)
                if end <= data.count {
                    let valueData = data.subdata(in: offset..<end)
                    handler(fieldNumber, wireType, valueData, &offset)
                }
                offset = min(end, data.count)
            default:
                break
            }
        }
    }

    // MARK: - TranslateRequest Encoding

    static func encodeTranslateRequest(
        sessionId: String,
        event: ASTEvent,
        sourceAudioData: Data? = nil,
        mode: String? = nil,
        sourceLanguage: String? = nil,
        targetLanguage: String? = nil
    ) -> Data {
//        os_log(.debug, "[Protobuf] → encode event=%d session=%@ mode=%@ src=%@ tgt=%@ audio=%d",
//               event.rawValue, sessionId, mode ?? "-", sourceLanguage ?? "-", targetLanguage ?? "-",
//               sourceAudioData?.count ?? 0)

        var body = Data()

        // Field 1: RequestMeta { session_id }
        var meta = Data()
        meta.append(encodeString(6, sessionId))
        body.append(encodeMessage(1, meta))

        // Field 2: event
        body.append(encodeInt32(2, event.rawValue))

        // Field 3: User { uid, did }
        var user = Data()
        user.append(encodeString(1, "ast_ios_client"))
        user.append(encodeString(2, "ast_ios_client"))
        body.append(encodeMessage(3, user))

        // Field 4: source_audio
        var audio = Data()
        audio.append(encodeString(4, "pcm"))
        audio.append(encodeInt32(7, 16000))
        audio.append(encodeInt32(8, 16))
        audio.append(encodeInt32(9, 1))
        if let audioData = sourceAudioData {
            audio.append(encodeBytes(14, audioData))
        }
        body.append(encodeMessage(4, audio))

        // Field 5: target_audio (only for s2s)
        if let mode = mode, mode == "s2s" {
            var targetAudio = Data()
            targetAudio.append(encodeString(4, "wav"))
            targetAudio.append(encodeInt32(7, 24000))
            body.append(encodeMessage(5, targetAudio))
        }

        // Field 6: ReqParams
        if let mode = mode {
            var req = Data()
            req.append(encodeString(1, mode))
            if let sl = sourceLanguage { req.append(encodeString(2, sl)) }
            if let tl = targetLanguage { req.append(encodeString(3, tl)) }
            body.append(encodeMessage(6, req))
        }

        // Field 7: denoise
        body.append(encodeBool(7, false))

//        os_log(.debug, "[Protobuf] → encoded %d bytes total", body.count)
        return body
    }

    // MARK: - TranslateResponse Decoding

    static func decodeTranslateResponse(from data: Data) -> ASTTranslateResponse {
        os_log(.debug, "[Protobuf] ← decode %d bytes raw", data.count)
        var response = ASTTranslateResponse(event: .none)

        decodeMessage(data) { fieldNumber, wireType, valueData, _ in
            switch fieldNumber {
            case 1:
                decodeMessage(valueData) { metaField, _, metaValue, _ in
                    switch metaField {
                    case 1: response.sessionId = String(data: metaValue, encoding: .utf8) ?? ""
                    case 3: response.statusCode = Int32(decodeVarintFromBytes(metaValue))
                    case 4: response.message = String(data: metaValue, encoding: .utf8) ?? ""
                    default: break
                    }
                }
            case 2:
                response.event = ASTEvent(rawValue: Int32(decodeVarintFromBytes(valueData))) ?? .none
            case 3:
                response.data = valueData
            case 4:
                response.text = String(data: valueData, encoding: .utf8) ?? ""
            case 5:
                response.startTime = Int32(decodeVarintFromBytes(valueData))
            case 6:
                response.endTime = Int32(decodeVarintFromBytes(valueData))
            case 7:
                response.spkChg = decodeVarintFromBytes(valueData) != 0
            case 8:
                response.mutedDurationMs = Int32(decodeVarintFromBytes(valueData))
            default: break
            }
        }

        os_log(.debug, "[Protobuf] ← decoded event=%d text=\"%@\" data=%d bytes",
               response.event.rawValue, String(response.text.prefix(30)), response.data.count)
        return response
    }

    private static func decodeVarintFromBytes(_ data: Data) -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt = 0
        for b in data {
            result |= UInt64(b & 0x7F) << shift
            if (b & 0x80) == 0 { break }
            shift += 7
        }
        return result
    }
}
