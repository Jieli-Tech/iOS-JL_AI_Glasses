//
//  SAUCBinaryProtocol.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

// MARK: - SAUC 帧

struct SAUCFrame {
    var messageType: UInt8
    var flags: UInt8
    var serialization: UInt8
    var compression: UInt8
    var sequence: Int32?
    var errorCode: UInt32?
    var payload: Data
}

// MARK: - SAUC 二进制编解码

enum SAUCBinaryProtocol {

    // Message type
    static let fullClientRequest: UInt8 = 0x1
    static let audioOnlyRequest: UInt8 = 0x2
    static let fullServerResponse: UInt8 = 0x9
    static let errorResponse: UInt8 = 0xF

    // flags
    private static let flagNoSequence: UInt8 = 0x0
    private static let flagPositiveSequence: UInt8 = 0x1
    private static let flagNegativeSequence: UInt8 = 0x2
    private static let flagNegativeWithSequence: UInt8 = 0x3

    // serialization / compression
    private static let serializationNone: UInt8 = 0x0
    private static let serializationJSON: UInt8 = 0x1
    private static let compressionNone: UInt8 = 0x0
    private static let compressionGzip: UInt8 = 0x1

    // MARK: - Encode

    /// full client request（JSON）
    static func encodeFullClientJSON(_ payload: Data) -> Data {
        var frame = Data()
        frame.append(0x11) // version=1, header size=4
        frame.append((fullClientRequest << 4) | flagNoSequence)
        frame.append((serializationJSON << 4) | compressionNone)
        frame.append(0x00)
        frame.appendUInt32BE(UInt32(payload.count))
        frame.append(payload)
        return frame
    }

    /// audio only request（raw PCM）
    static func encodeAudioOnly(_ pcm: Data, isLast: Bool) -> Data {
        var frame = Data()
        frame.append(0x11)
        let flags = isLast ? flagNegativeSequence : flagNoSequence
        frame.append((audioOnlyRequest << 4) | flags)
        frame.append((serializationNone << 4) | compressionNone)
        frame.append(0x00)
        frame.appendUInt32BE(UInt32(pcm.count))
        frame.append(pcm)
        return frame
    }

    // MARK: - Decode

    /// 解析服务端二进制帧。
    /// 客户端默认 no compression，v1 暂不处理 gzip 响应，gzip 帧返回 nil。
    static func parseServerFrame(_ data: Data) -> SAUCFrame? {
        guard data.count >= 4 else { return nil }

        let byte1 = data[1]
        let byte2 = data[2]
        let messageType = (byte1 >> 4) & 0x0F
        let flags = byte1 & 0x0F
        let serialization = (byte2 >> 4) & 0x0F
        let compression = byte2 & 0x0F

        var offset = 4
        var sequence: Int32?
        if flags == flagPositiveSequence || flags == flagNegativeWithSequence {
            guard offset + 4 <= data.count else { return nil }
            sequence = data.readInt32BE(at: offset)
            offset += 4
        }

        var errorCode: UInt32?
        if messageType == errorResponse {
            guard offset + 4 <= data.count else { return nil }
            errorCode = data.readUInt32BE(at: offset)
            offset += 4
        }

        guard offset + 4 <= data.count else { return nil }
        let payloadSize = Int(data.readUInt32BE(at: offset))
        offset += 4
        guard payloadSize >= 0, offset + payloadSize <= data.count else { return nil }

        if compression == compressionGzip {
            // v1 不启用压缩；若服务端仍返回 gzip，需后续补充 gzip inflate
            return nil
        }

        let payload = data.subdata(in: offset..<(offset + payloadSize))
        return SAUCFrame(
            messageType: messageType,
            flags: flags,
            serialization: serialization,
            compression: compression,
            sequence: sequence,
            errorCode: errorCode,
            payload: payload
        )
    }
}

// MARK: - Data 大端读写

private extension Data {
    mutating func appendUInt32BE(_ value: UInt32) {
        var v = value.bigEndian
        append(Data(bytes: &v, count: MemoryLayout<UInt32>.size))
    }

    func readUInt32BE(at offset: Int) -> UInt32 {
        let b0 = UInt32(self[offset])
        let b1 = UInt32(self[offset + 1])
        let b2 = UInt32(self[offset + 2])
        let b3 = UInt32(self[offset + 3])
        return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
    }

    func readInt32BE(at offset: Int) -> Int32 {
        Int32(bitPattern: readUInt32BE(at: offset))
    }
}
