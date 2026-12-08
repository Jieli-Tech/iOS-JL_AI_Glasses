//
//  SpeechSigner.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import CommonCrypto

/// 火山引擎 HTTP-SHA256 鉴权签名（AWS Signature V4 风格）
class SpeechSigner {

    // MARK: - Constants

    private let service = "translate"
    private let region = "cn-north-1"
    private let action = "SpeechTranslate"
    private let version = "2020-06-01"
    private let host = "translate.volces.com"
    private let path = "/api/translate/speech/v1/"

    // MARK: - Public

    func generateWebSocketURL(accessKey: String, secretKey: String) throws -> URL {
        let now = Date()
        let xDate = formatXDate(now)
        let shortDate = formatShortDate(now)

        // 1. Build canonical query params (excludes X-Signature)
        var queryParams: [(String, String)] = [
            ("Action", action),
            ("Version", version),
            ("X-Algorithm", "HMAC-SHA256"),
            ("X-Credential", "\(accessKey)/\(shortDate)/\(region)/\(service)/request"),
            ("X-Date", xDate),
            ("X-NotSignBody", ""),
            ("X-SignedHeaders", ""),
            ("X-SignedQueries", "Action;Version;X-Algorithm;X-Credential;X-Date;X-NotSignBody;X-SignedHeaders;X-SignedQueries")
        ]

        // Sort by key
        queryParams.sort { $0.0 < $1.0 }

        // 2. Build query string WITHOUT X-Signature (canonical request uses pre-signature query)
        let preSigQueryString = queryParams.map { key, value in
            "\(percentEncode(key))=\(percentEncode(value))"
        }.joined(separator: "&")

        // 3. Canonical request (must include SHA-256 of empty body)
        let canonicalRequest = "GET\n\(path)\n\(preSigQueryString)\n\n\n\n\(sha256(""))"
        let canonicalRequestHash = sha256(canonicalRequest)

        // 4. String to sign
        let stringToSign = "HMAC-SHA256\n\(xDate)\n\(shortDate)/\(region)/\(service)/request\n\(canonicalRequestHash)"

        // 5. Signing key
        let kDate = hmacSHA256(key: Data(secretKey.utf8), data: shortDate)
        let kRegion = hmacSHA256(key: kDate, data: region)
        let kService = hmacSHA256(key: kRegion, data: service)
        let kSigning = hmacSHA256(key: kService, data: "request")

        // 6. Signature
        let signature = hmacSHA256Hex(key: kSigning, data: stringToSign)

        // 7. Insert X-Signature into param map and re-sort before building final query
        queryParams.append(("X-Signature", signature))
        queryParams.sort { $0.0 < $1.0 }

        let finalQuery = queryParams.map { key, value in
            "\(percentEncode(key))=\(percentEncode(value))"
        }.joined(separator: "&")

        // 8. Build final URL
        let urlString = "wss://\(host)\(path)?\(finalQuery)"

        guard let url = URL(string: urlString) else {
            throw SignerError.invalidURL
        }

        return url
    }

    // MARK: - Helpers

    private func formatXDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }

    private func formatShortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd"
        return formatter.string(from: date)
    }

    private func sha256(_ string: String) -> String {
        guard let data = string.data(using: .utf8) else { return "" }
        var hash = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { ptr in
            _ = CC_SHA256(ptr.baseAddress, CC_LONG(data.count), &hash)
        }
        return hash.map { String(format: "%02x", $0) }.joined()
    }

    /// HMAC-SHA256 returning raw Data (used for signing key derivation chain)
    private func hmacSHA256(key: Data, data: String) -> Data {
        guard let msgData = data.data(using: .utf8) else { return Data() }
        var result = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        key.withUnsafeBytes { keyPtr in
            msgData.withUnsafeBytes { dataPtr in
                _ = CCHmac(
                    CCHmacAlgorithm(kCCHmacAlgSHA256),
                    keyPtr.baseAddress, key.count,
                    dataPtr.baseAddress, msgData.count,
                    &result
                )
            }
        }
        return Data(result)
    }

    /// HMAC-SHA256 returning hex string (used for final signature)
    private func hmacSHA256Hex(key: Data, data: String) -> String {
        var result = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        let msgData = data.data(using: .utf8) ?? Data()
        key.withUnsafeBytes { keyPtr in
            msgData.withUnsafeBytes { dataPtr in
                _ = CCHmac(
                    CCHmacAlgorithm(kCCHmacAlgSHA256),
                    keyPtr.baseAddress, key.count,
                    dataPtr.baseAddress, msgData.count,
                    &result
                )
            }
        }
        return result.map { String(format: "%02x", $0) }.joined()
    }

    private func percentEncode(_ string: String) -> String {
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~")
        return string.addingPercentEncoding(withAllowedCharacters: unreserved) ?? string
    }
}

enum SignerError: Error {
    case invalidURL
    case missingCredentials
}
