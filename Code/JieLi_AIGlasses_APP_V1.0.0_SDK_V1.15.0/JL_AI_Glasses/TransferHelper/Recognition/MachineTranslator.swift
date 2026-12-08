//
//  MachineTranslator.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/25.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper

/// 机器翻译大模型客户端（批量文本翻译）
///
/// 接口：POST https://openspeech.bytedance.com/api/v3/machine_translation/matx_translate
/// 返回的 `translation_list` 与请求的 `text_list` 一一对应。
final class MachineTranslator {

    static let shared = MachineTranslator()

    private let endpoint = "https://openspeech.bytedance.com/api/v3/machine_translation/matx_translate"
    private let batchSize = 16
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)
    }

    // MARK: - Public

    /// 批量翻译。成功时 completion 返回与 `texts` 一一对应的译文数组；任一批失败返回 nil。
    func translate(
        sourceLanguage: String?,
        targetLanguage: String,
        texts: [String],
        completion: @escaping ([String]?) -> Void
    ) {
        let cleaned = texts.filter { !$0.isEmpty }
        guard !cleaned.isEmpty else {
            completion([])
            return
        }

        var batches: [[String]] = []
        var current: [String] = []
        for text in cleaned {
            current.append(text)
            if current.count == batchSize {
                batches.append(current)
                current = []
            }
        }
        if !current.isEmpty {
            batches.append(current)
        }

        // 用索引保存每批结果，避免并发返回顺序错乱导致译文与原文错位
        let lock = NSLock()
        var batchResults: [Int: [String]] = [:]
        let group = DispatchGroup()
        for (index, batch) in batches.enumerated() {
            group.enter()
            translateBatch(sourceLanguage: sourceLanguage, targetLanguage: targetLanguage, texts: batch) { batchResult in
                lock.lock()
                if let batchResult = batchResult {
                    batchResults[index] = batchResult
                }
                lock.unlock()
                group.leave()
            }
        }

        group.notify(queue: .global()) {
            var ordered: [String] = []
            for index in 0..<batches.count {
                if let result = batchResults[index] {
                    ordered.append(contentsOf: result)
                }
            }
            JLLogManager.logLevel(.DEBUG, content: "[MT] 📥 译文按批返回=\(ordered)")
            let ok = ordered.count == cleaned.count
            if !ok {
                JLLogManager.logLevel(.ERROR, content: "[MT] 翻译结果数量不一致 \(ordered.count)/\(cleaned.count)")
            }
            completion(ok ? ordered : nil)
        }
    }

    // MARK: - Private

    private func translateBatch(
        sourceLanguage: String?,
        targetLanguage: String,
        texts: [String],
        completion: @escaping ([String]?) -> Void
    ) {
        guard let key = TranslateKeyManager.shared.simulInterpretKey else {
            JLLogManager.logLevel(.ERROR, content: "[MT] 缺少翻译凭证")
            completion(nil)
            return
        }

        var request = URLRequest(url: URL(string: endpoint)!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key.appId, forHTTPHeaderField: "X-Api-App-Key")
        request.setValue(key.accessToken, forHTTPHeaderField: "X-Api-Access-Key")
        request.setValue(TranslateKeyManager.machineTranslationResourceId, forHTTPHeaderField: "X-Api-Resource-Id")
        request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Api-Request-Id")

        var body: [String: Any] = [
            "target_language": targetLanguage,
            "text_list": texts
        ]
        if let sourceLanguage = sourceLanguage, !sourceLanguage.isEmpty {
            body["source_language"] = sourceLanguage
        }
        request.httpBody = try? JSONSerialization.data(withJSONObject: body, options: [])

        JLLogManager.logLevel(.DEBUG, content: "[MT] 📤 请求 resource=\(TranslateKeyManager.machineTranslationResourceId) appId=\(key.appId.prefix(4))... 条数=\(texts.count) src=\(sourceLanguage ?? "auto") tgt=\(targetLanguage)")

        let task = session.dataTask(with: request) { data, _, error in
            if let error = error {
                JLLogManager.logLevel(.ERROR, content: "[MT] 请求失败: \(error.localizedDescription)")
                completion(nil)
                return
            }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let code = json["code"] as? Int,
                  code == 20000000,
                  let dataDict = json["data"] as? [String: Any],
                  let list = dataDict["translation_list"] as? [[String: Any]] else {
                let raw = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                JLLogManager.logLevel(.ERROR, content: "[MT] 响应异常: \(raw)")
                completion(nil)
                return
            }
            let translations = list.compactMap { $0["translation"] as? String }
            completion(translations.count == texts.count ? translations : nil)
        }
        task.resume()
    }
}
