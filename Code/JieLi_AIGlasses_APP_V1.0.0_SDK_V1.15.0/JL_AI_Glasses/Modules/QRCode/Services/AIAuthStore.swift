//
//  AIAuthStore.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import CryptoKit
import Foundation
import JLLogHelper

/// AI 认证信息沙盒存储器：AES-256-GCM 加密落盘 + 有效期管理。
///
/// - 密钥 = SHA256(TranslateKeyManager.storageSecret) 派生的 256 位对称密钥
/// - 过期规则：扫码入库 7 天后过期，同时校验二维码自带有效期，取更早已过期者
/// - 过期或解密失败均清理本地文件，视为无有效凭证
final class AIAuthStore {

    static let shared = AIAuthStore()

    /// 扫码入库后的本地有效期（7 天）
    private static let localValidityInterval: TimeInterval = 7 * 24 * 3600

    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AIAuth", isDirectory: true)
        if FileManager.default.fileExists(atPath: dir.path) == false {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        fileURL = dir.appendingPathComponent("ai_auth.enc")
    }

    // MARK: - 存取接口

    /// 保存扫码解析出的认证信息
    func save(_ message: AIAuthMessage) -> Bool {
        guard message.isExpired() == false else {
            JLLogManager.logLevel(.DEBUG, content: "[AIAuthStore] 拒绝保存已过期的认证信息")
            return false
        }
        guard let plain = try? encoder.encode(message) else {
            JLLogManager.logLevel(.ERROR, content: "[AIAuthStore] 认证信息编码失败")
            return false
        }
        guard let sealed = try? AES.GCM.seal(plain, using: symmetricKey()),
              let combined = sealed.combined else {
            JLLogManager.logLevel(.ERROR, content: "[AIAuthStore] 认证信息加密失败")
            return false
        }
        let envelope = Envelope(cipherData: combined, scannedAtMillis: Int64(Date().timeIntervalSince1970 * 1000))
        guard let data = try? encoder.encode(envelope) else {
            JLLogManager.logLevel(.ERROR, content: "[AIAuthStore] 存储信封编码失败")
            return false
        }
        do {
            try data.write(to: fileURL, options: .atomic)
            JLLogManager.logLevel(.DEBUG, content: "[AIAuthStore] 认证信息已加密保存")
            return true
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[AIAuthStore] 写入沙盒失败: \(error.localizedDescription)")
            return false
        }
    }

    /// 读取当前有效认证信息；不存在或已过期返回 nil（过期会自动清理）
    func loadCurrent() -> AIAuthMessage? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        guard let data = try? Data(contentsOf: fileURL),
              let envelope = try? decoder.decode(Envelope.self, from: data) else {
            clear()
            return nil
        }
        guard let plain = try? AES.GCM.open(try AES.GCM.SealedBox(combined: envelope.cipherData), using: symmetricKey()),
              let message = try? decoder.decode(AIAuthMessage.self, from: plain) else {
            JLLogManager.logLevel(.ERROR, content: "[AIAuthStore] 认证信息解密失败，清理存储")
            clear()
            return nil
        }
        if isExpired(envelope: envelope, message: message) {
            JLLogManager.logLevel(.DEBUG, content: "[AIAuthStore] 认证信息已过期，需重新扫码")
            clear()
            return nil
        }
        return message
    }

    /// 是否存在有效期内且未过期的认证信息
    func hasValidAuth() -> Bool {
        return loadCurrent() != nil
    }

    /// 清理本地认证信息
    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    // MARK: - 过期判定

    private func isExpired(envelope: Envelope, message: AIAuthMessage) -> Bool {
        let nowMillis = Int64(Date().timeIntervalSince1970 * 1000)
        let scannedAt = envelope.scannedAtMillis
        let localExpire = scannedAt + Int64(Self.localValidityInterval * 1000)
        // 取「本地 7 天」与「二维码自带有效期」更早已过期者
        let expire = min(localExpire, message.expireTimeMillis)
        return nowMillis >= expire
    }

    // MARK: - 密钥派生

    private func symmetricKey() -> SymmetricKey {
        let digest = SHA256.hash(data: Data(TranslateKeyManager.storageSecret.utf8))
        return SymmetricKey(data: digest)
    }

    // MARK: - 沙盒信封

    private struct Envelope: Codable {
        var cipherData: Data
        var scannedAtMillis: Int64
    }
}
