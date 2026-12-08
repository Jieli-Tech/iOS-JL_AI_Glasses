//Created by EzioChan on 2026/7/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import Foundation
import Security

/// 密钥管理模块 — 单例管理所有第三方服务密钥，存储至 iOS Keychain
class KeyAuthManager {
    static let shared = KeyAuthManager()

    // MARK: - Key Types

    struct TranslationKey: Codable {
        let accessKey: String
        let secretKey: String
    }

    struct TTSKey: Codable {
        let accessToken: String
        let appId: String
        let secretKey: String
    }

    struct SimulInterpretKey: Codable {
        let appId: String
        let accessToken: String
        let resourceId: String
    }

    // MARK: - Properties

    private(set) var translationKey: TranslationKey?
    private(set) var ttsKey: TTSKey?
    private(set) var simulInterpretKey: SimulInterpretKey?

    private let translationKeyTag = "com.zh-jieli.AITranslateDemo.translationKey"
    private let ttsKeyTag = "com.zh-jieli.AITranslateDemo.ttsKey"
    private let simulKeyTag = "com.zh-jieli.AITranslateDemo.simulInterpretKey"

    // MARK: - Init

    private init() {
        loadKeys()
    }

    // MARK: - Public API

    func updateTranslationKey(accessKey: String, secretKey: String) {
        let key = TranslationKey(accessKey: accessKey, secretKey: secretKey)
        translationKey = key
        save(key, tag: translationKeyTag)
    }

    func updateTTSKey(accessToken: String, appId: String, secretKey: String) {
        let key = TTSKey(accessToken: accessToken, appId: appId, secretKey: secretKey)
        ttsKey = key
        save(key, tag: ttsKeyTag)
    }

    // MARK: - Keychain Operations

    private func loadKeys() {
        translationKey = load(TranslationKey.self, tag: translationKeyTag)
            ?? defaultTranslationKey
        ttsKey = load(TTSKey.self, tag: ttsKeyTag)
            ?? defaultTTSKey
        simulInterpretKey = load(SimulInterpretKey.self, tag: simulKeyTag)
            ?? defaultSimulKey
    }

    private func save<T: Codable>(_ value: T, tag: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: tag,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let updateQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: tag
        ]

        let updateStatus = SecItemUpdate(updateQuery as CFDictionary, [
            kSecValueData as String: data
        ] as CFDictionary)

        if updateStatus == errSecItemNotFound {
            SecItemAdd(query as CFDictionary, nil)
        }
    }

    private func load<T: Codable>(_ type: T.Type, tag: String) -> T? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: tag,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    // MARK: - Default Keys

    private var defaultTranslationKey: TranslationKey {
        TranslationKey(
            accessKey: "YOUR_TRANSLATION_ACCESS_KEY",
            secretKey: "YOUR_TRANSLATION_SECRET_KEY"
        )
    }

    private var defaultTTSKey: TTSKey {
        TTSKey(
            accessToken: "YOUR_TTS_ACCESS_TOKEN",
            appId: "YOUR_TTS_APP_ID",
            secretKey: "YOUR_TTS_SECRET_KEY"
        )
    }

    private var defaultSimulKey: SimulInterpretKey {
        SimulInterpretKey(
            appId: "YOUR_SIMUL_APP_ID",
            accessToken: "YOUR_SIMUL_ACCESS_TOKEN",
            resourceId: "volc.service_type.10053"
        )
    }
}
