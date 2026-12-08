//
//  NetworkManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Alamofire
import Foundation
import JLLogHelper
import RswiftResources

/// 网络请求管理器 — JLEBike API
/// POST JSON Body + JWT Bearer Token + 401 自动刷新
final class NetworkManager {

    static let shared = NetworkManager()

    private let session: Session
    private let storage = JWTStorage.shared

    /// 防止并发刷新的锁 + 等待队列
    private let refreshLock = NSLock()
    private var isRefreshing = false
    private var pendingCompletions: [(Result<Void, APIError>) -> Void] = []

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = APIConfiguration.timeoutInterval
        config.timeoutIntervalForResource = APIConfiguration.timeoutInterval
        session = Session(configuration: config)
    }

    // MARK: - 核心请求

    func request<T: Codable>(
        route: APIRoute,
        completion: @escaping (Result<T, APIError>) -> Void
    ) {
        performRequest(route: route, completion: completion)
    }

    private func performRequest<T: Codable>(
        route: APIRoute,
        completion: @escaping (Result<T, APIError>) -> Void
    ) {
        let url = route.url
        let headers = buildHeaders(for: route)

        logRequest(url: url, route: route)

        let encoding: ParameterEncoding = route.body != nil
            ? JSONEncoding.default
            : URLEncoding.default

        let startTime = Date()
        session.request(
            url,
            method: .post,
            parameters: route.body?.dictionary,
            encoding: encoding,
            headers: HTTPHeaders(headers)
        )
        .validate()
        .responseData { [weak self] response in
            let elapsed = String(format: "%.2f", Date().timeIntervalSince(startTime) * 1000)
            JLLogManager.logLevel(.DEBUG, content: "[NetworkManager] \(route.path) elapsed: \(elapsed)ms")
            self?.handleResponse(
                response: response,
                url: url,
                route: route,
                completion: completion
            )
        }
    }

    // MARK: - Headers

    private func buildHeaders(for route: APIRoute) -> [String: String] {
        var headers: [String: String] = [
            "Content-Type": "application/json"
        ]
        if route.requiresAuth, let token = storage.accessToken {
            headers["jwt"] = token
        }
        return headers
    }

    // MARK: - 响应处理

    private func handleResponse<T: Codable>(
        response: AFDataResponse<Data>,
        url: String,
        route: APIRoute,
        completion: @escaping (Result<T, APIError>) -> Void
    ) {
        let statusCode = response.response?.statusCode ?? 0

        switch response.result {
        case .success(let data):
            logResponse(url: url, statusCode: statusCode, response: data)

            if let raw = String(data: data, encoding: .utf8) {
                JLLogManager.logLevel(.DEBUG, content: "[NetworkManager] response: \(raw)")
            }

            // 先尝试解析
            do {
                let decoder = JSONDecoder()
                let base = try decoder.decode(ServerResponse<T>.self, from: data)

                if base.code == 0 {
                    if let d = base.data {
                        completion(.success(d))
                    } else if T.self == EmptyResponse.self {
                        completion(.success(EmptyResponse() as! T))
                    } else {
                        completion(.failure(.parsingError(R.string.localizable.responseDataIsEmpty())))
                    }
                } else {
                    // 服务器业务错误
                    let err = APIError.fromServerCode(base.code, message: base.msg)
                    completion(.failure(err))
                }
            } catch {
                // 解析失败，尝试判断是否为 401
                if statusCode == 401 {
                    handleUnauthorized(route: route, completion: completion)
                } else {
                    JLLogManager.logLevel(.ERROR, content: R.string.localizable.parseError(error.localizedDescription))
                    completion(.failure(.parsingError(error.localizedDescription)))
                }
            }

        case .failure(let error):
            logError(url: url, error: error)
            let apiError: APIError
            if let afError = error.asAFError {
                switch afError {
                case .sessionTaskFailed(let urlError as URLError):
                    switch urlError.code {
                    case .notConnectedToInternet: apiError = .noNetwork
                    case .timedOut:               apiError = .timeout
                    default:                      apiError = .networkError(urlError.localizedDescription)
                    }
                default:
                    apiError = .networkError(error.localizedDescription)
                }
            } else {
                apiError = .networkError(error.localizedDescription)
            }
            completion(.failure(apiError))
        }
    }

    // MARK: - 401 处理

    private func handleUnauthorized<T: Codable>(
        route: APIRoute,
        completion: @escaping (Result<T, APIError>) -> Void
    ) {
        refreshLock.lock()
        defer { refreshLock.unlock() }

        // 已经过期一次，不重复刷新
        if isRefreshing {
            pendingCompletions.append { result in
                switch result {
                case .success:
                    self.performRequest(route: route, completion: completion)
                case .failure(let err):
                    completion(.failure(err))
                }
            }
            return
        }

        isRefreshing = true

        // 发起刷新
        performRequest(route: .refreshToken) { [weak self] (result: Result<AppTokenVo, APIError>) in
            guard let self = self else { return }

            self.refreshLock.lock()
            defer { self.refreshLock.unlock() }

            switch result {
            case .success(let vo):
                self.storage.accessToken = vo.accessToken
                self.isRefreshing = false
                let queue = self.pendingCompletions
                self.pendingCompletions = []
                // 通知等待队列
                for cb in queue { cb(.success(())) }
                // 重试原请求
                self.performRequest(route: route, completion: completion)

            case .failure(let err):
                self.isRefreshing = false
                let queue = self.pendingCompletions
                self.pendingCompletions = []
                for cb in queue { cb(.failure(err)) }
                completion(.failure(err))
            }
        }
    }

    // MARK: - 取消

    func cancelAllRequests() {
        session.cancelAllRequests()
    }

    // MARK: - 日志

    private func logRequest(url: String, route: APIRoute) {
        var msg = "\n========== REQUEST ==========\n"
        msg += "Path: \(route.path)\n"
        msg += "URL: \(url)\n"
        msg += "Method: POST\n"
        let headers = buildHeaders(for: route)
        if !headers.isEmpty {
            msg += "Headers: \(headers)\n"
        }
        if let body = route.body {
            if let jsonData = try? JSONEncoder().encode(body),
               let jsonStr = String(data: jsonData, encoding: .utf8) {
                msg += "Body: \(jsonStr)\n"
            }
        } else {
            msg += "Body: (empty)\n"
        }
        msg += "============================"
        JLLogManager.logLevel(.DEBUG, content: msg)
    }

    private func logResponse(url: String, statusCode: Int, response: Data?) {
        var msg = "\n========== RESPONSE ==========\n"
        msg += "URL: \(url)\n"
        msg += "Status: \(statusCode)\n"
        if let data = response, let json = String(data: data, encoding: .utf8) {
            msg += "Body: \(json)\n"
        }
        msg += "============================="
        JLLogManager.logLevel(.DEBUG, content: msg)
    }

    private func logError(url: String, error: Error) {
        JLLogManager.logLevel(.ERROR, content: "Request failed: \(url) error: \(error.localizedDescription)")
    }
}

// MARK: - Encodable → [String: Any]

private extension Encodable {
    var dictionary: [String: Any]? {
        guard let data = try? JSONEncoder().encode(self),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return dict
    }
}
