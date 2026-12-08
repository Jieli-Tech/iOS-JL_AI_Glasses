//
//  ChatImageUploader.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RxSwift

/// 图片上传抽象
protocol ChatImageUploading {

    /// 上传图片，返回云端引用（Base64 data URL / Files API file_id）
    func upload(_ data: Data, mimeType: String) -> Observable<ChatUploadedImage>
}

/// 图片上传实现：统一走 Files API
///
/// 小图 Base64 内联由调用方（ChatImageProcessor）自行判断，这里只负责大图上传。
final class ChatImageUploader: ChatImageUploading {

    /// 凭证提供者：每次上传时实时读取，避免长期持有构建期的旧快照
    private let keyProvider: () -> TranslateKeyManager.LLMKey?

    // MARK: - 初始化

    init(keyProvider: @escaping () -> TranslateKeyManager.LLMKey? = { TranslateKeyManager.shared.currentLLMKey() }) {
        self.keyProvider = keyProvider
    }

    // MARK: - ChatImageUploading

    func upload(_ data: Data, mimeType: String) -> Observable<ChatUploadedImage> {
        Observable.create { [weak self] observer in
            guard let self = self else {
                observer.onCompleted()
                return Disposables.create()
            }
            JLLogManager.logLevel(.DEBUG, content: "[AIChatImage] Files API 上传 \(data.count) bytes mime=\(mimeType)")
            self.uploadViaFilesAPI(data: data, mimeType: mimeType) { result in
                switch result {
                case .success(let fileId):
                    observer.onNext(ChatUploadedImage(kind: .fileId, value: fileId))
                    observer.onCompleted()
                case .failure(let error):
                    observer.onError(error)
                }
            }
            return Disposables.create()
        }
    }

    // MARK: - Files API

    private func uploadViaFilesAPI(data: Data,
                                   mimeType: String,
                                   completion: @escaping (Result<String, ChatError>) -> Void) {
        let key = keyProvider()
        guard let apiKey = key?.apiKey, !apiKey.isEmpty,
              let baseURL = key?.baseURL, !baseURL.isEmpty else {
            completion(.failure(ChatError.missingLLMKey))
            return
        }
        guard let url = URL(string: baseURL + "/files") else {
            completion(.failure(ChatError.serverRejected(statusCode: 0, message: "invalid files url")))
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let boundary = "JL_AI_Glasses_\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.makeMultipartBody(boundary: boundary, data: data, mimeType: mimeType)

        let task = URLSession.shared.dataTask(with: request) { responseData, response, error in
            if let error = error {
                let nsError = error as NSError
                let text = "[AIChatImage] Files API 失败: \(error.localizedDescription) code=\(nsError.code)"
                JLLogManager.logLevel(.ERROR, content: text)
                if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorTimedOut {
                    completion(.failure(.llmTimeout))
                } else {
                    completion(.failure(.network))
                }
                return
            }
            let httpStatus = (response as? HTTPURLResponse)?.statusCode ?? -1
            let bodyPrefix = Self.bodyPrefix(responseData, limit: 200)
            guard let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let responseData = responseData,
                  let json = (try? JSONSerialization.jsonObject(with: responseData)) as? [String: Any],
                  let fileId = json["id"] as? String else {
                let text = "[AIChatImage] Files API 非 2xx status=\(httpStatus) body=\(bodyPrefix)"
                JLLogManager.logLevel(.ERROR, content: text)
                completion(.failure(.serverRejected(statusCode: httpStatus, message: bodyPrefix)))
                return
            }
            let successText = "[AIChatImage] Files API 上传成功 fileId=\(fileId) "
                + "bytes=\(data.count) status=\(http.statusCode)"
            JLLogManager.logLevel(.DEBUG, content: successText)
            completion(.success(fileId))
        }
        task.resume()
    }

    private static func bodyPrefix(_ data: Data?, limit: Int) -> String {
        guard let data = data else { return "" }
        return String(decoding: data.prefix(limit), as: UTF8.self)
    }

    private static func makeMultipartBody(boundary: String, data: Data, mimeType: String) -> Data {
        var body = Data()
        func append(_ string: String) {
            if let bytes = string.data(using: .utf8) {
                body.append(bytes)
            }
        }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"purpose\"\r\n\r\n")
        append("user_data\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"image\"\r\n")
        append("Content-Type: \(mimeType)\r\n\r\n")
        body.append(data)
        append("\r\n--\(boundary)--\r\n")
        return body
    }
}
