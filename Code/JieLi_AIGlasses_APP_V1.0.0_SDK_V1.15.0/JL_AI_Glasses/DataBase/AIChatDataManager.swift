//
//  AIChatDataManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import FMDB
import JLLogHelper

/// AI 对话持久化抽象：对话文本、图片路径、反馈、response 链，按用户/设备隔离
protocol ChatPersistence: AnyObject {

    /// 读写作用域（装配时绑定：user_id + device_uuid）
    var scope: ChatStorageScope { get set }

    /// 提交一轮完成对话（图片先落盘，再写库）
    func appendCommittedTurn(_ turn: ChatTurn)

    /// 最新一页 turn（默认 20 条）
    func loadLatest(pageSize: Int) -> [ChatTurn]

    /// 更早一页 turn（cursor 为当前最早一条的 createdAt 时间戳）
    func loadBefore(cursor: String, pageSize: Int) -> [ChatTurn]

    /// 本地历史回显（不作为在线 LLM 上下文）
    func loadRecentMessages(limit: Int) -> [ChatTurn]

    /// 回写消息反馈
    func updateFeedback(messageId: String, feedback: ChatFeedback)

    /// 保存本轮 response_id（断点恢复/离线回显）
    func saveResponseId(turnId: String, responseId: String)

    /// 删除会话及其消息、图片
    func deleteSession(_ sessionId: Int64)

    /// 清理当前用户全部数据与图片
    func clearUserData()

    /// 清理当前设备全部数据与图片
    func clearDeviceData()
}

/// AI 对话统一持久化管理器（FMDB，按用户/设备隔离）
final class AIChatDataManager: ChatPersistence {

    static let shared = AIChatDataManager()

    private let queue: FMDatabaseQueue
    private let sessionTable = "chat_session"
    private let messageTable = "chat_message"

    var scope: ChatStorageScope = ChatStorageScope(userId: 0, deviceUuid: "local") {
        didSet {
            JLLogManager.logLevel(.DEBUG, content: "[AIChatData] scope 变更 userId=\(scope.userId) deviceUuid=\(scope.deviceUuid)")
        }
    }

    // MARK: - 路径

    private static var documentsDirectory: String {
        NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first ?? NSTemporaryDirectory()
    }

    /// 当前 scope 的图片目录
    private var imageDirectory: String {
        let base = (Self.documentsDirectory as NSString).appendingPathComponent("AIChatImages")
        let userDir = (base as NSString).appendingPathComponent(String(scope.userId))
        return (userDir as NSString).appendingPathComponent(scope.deviceUuid)
    }

    private static func databasePath() -> String {
        let documents = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first
        let fileName = "jl_ai_chat.db"
        if let documents = documents {
            return (documents as NSString).appendingPathComponent(fileName)
        }
        return fileName
    }

    // MARK: - 初始化

    private init() {
        guard let q = FMDatabaseQueue(path: Self.databasePath()) else {
            fatalError("AIChatDataManager: 无法创建数据库队列")
        }
        self.queue = q
        createTablesIfNeeded()
        JLLogManager.logLevel(.DEBUG, content: "[AIChatData] 初始化完成")
    }

    private func createTablesIfNeeded() {
        queue.inDatabase { db in
            let sessionSQL = """
                CREATE TABLE IF NOT EXISTS \(self.sessionTable) (
                    id                  INTEGER PRIMARY KEY AUTOINCREMENT,
                    user_id             INTEGER NOT NULL DEFAULT 0,
                    device_uuid         TEXT NOT NULL DEFAULT '',
                    device_session_id   INTEGER DEFAULT 0,
                    started_at          REAL NOT NULL,
                    ended_at            REAL,
                    status              TEXT DEFAULT ''
                );
            """
            let sessionIndexSQL = """
                CREATE INDEX IF NOT EXISTS idx_chat_session_scope
                ON \(self.sessionTable)(user_id, device_uuid);
            """
            let messageSQL = """
                CREATE TABLE IF NOT EXISTS \(self.messageTable) (
                    id             TEXT PRIMARY KEY NOT NULL,
                    turn_id        TEXT NOT NULL,
                    session_id     INTEGER NOT NULL DEFAULT 0,
                    user_id        INTEGER NOT NULL DEFAULT 0,
                    device_uuid    TEXT NOT NULL DEFAULT '',
                    role           TEXT NOT NULL,
                    content        TEXT DEFAULT '',
                    image_paths    TEXT DEFAULT '[]',
                    feedback       TEXT DEFAULT 'none',
                    response_id    TEXT DEFAULT '',
                    created_at     REAL NOT NULL,
                    sort_order     INTEGER NOT NULL DEFAULT 0
                );
            """
            let messageScopeIndexSQL = """
                CREATE INDEX IF NOT EXISTS idx_chat_message_scope
                ON \(self.messageTable)(user_id, device_uuid);
            """
            let messageSessionIndexSQL = """
                CREATE INDEX IF NOT EXISTS idx_chat_message_session
                ON \(self.messageTable)(session_id);
            """
            do {
                try db.executeUpdate(sessionSQL, values: nil)
                try db.executeUpdate(sessionIndexSQL, values: nil)
                try db.executeUpdate(messageSQL, values: nil)
                try db.executeUpdate(messageScopeIndexSQL, values: nil)
                try db.executeUpdate(messageSessionIndexSQL, values: nil)
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AIChatData] 建表失败: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - 写入

    func appendCommittedTurn(_ turn: ChatTurn) {
        queue.inTransaction { db, _ in
            let sessionId = self.findOrCreateSession(db: db, turn: turn)
            let imageRefs = self.writeImages(for: turn, db: db)
            let imagePaths = imageRefs.map { $0.relativePath }
            self.insertMessage(db: db,
                               id: turn.turnId.uuidString + "_u",
                               turnId: turn.turnId.uuidString,
                               sessionId: sessionId,
                               role: "user",
                               content: turn.userText,
                               imagePaths: imagePaths,
                               responseId: "",
                               createdAt: turn.createdAt,
                               sortOrder: 0)
            self.insertMessage(db: db,
                               id: turn.turnId.uuidString + "_a",
                               turnId: turn.turnId.uuidString,
                               sessionId: sessionId,
                               role: "assistant",
                               content: turn.assistantText,
                               imagePaths: [],
                               responseId: turn.responseId ?? "",
                               createdAt: turn.createdAt,
                               sortOrder: 1)
            if let responseId = turn.responseId, !responseId.isEmpty {
                // response 链落库：由 saveResponseId 接口统一负责，这里仅记录
            }
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatData] 提交 turn=\(turn.turnId.uuidString)")
    }

    private func findOrCreateSession(db: FMDatabase, turn: ChatTurn) -> Int64 {
        if let rs = try? db.executeQuery(
            "SELECT id FROM \(sessionTable) WHERE user_id = ? AND device_uuid = ? AND device_session_id = ?",
            values: [scope.userId, scope.deviceUuid, turn.deviceSessionId ?? 0]
        ), rs.next() {
            let id = rs.longLongInt(forColumn: "id")
            rs.close()
            return id
        }
        try? db.executeUpdate(
            "INSERT INTO \(sessionTable)(user_id, device_uuid, device_session_id, started_at, status) VALUES (?, ?, ?, ?, 'committed')",
            values: [scope.userId, scope.deviceUuid, turn.deviceSessionId ?? 0, turn.createdAt.timeIntervalSince1970]
        )
        return db.lastInsertRowId
    }

    private func writeImages(for turn: ChatTurn, db: FMDatabase) -> [ChatImageRef] {
        var refs: [ChatImageRef] = []
        var index = 0
        for part in turn.userContent {
            let imageData: Data
            let mimeType: String
            switch part {
            case .image(let data, let mime):
                imageData = data
                mimeType = mime
            case .uploadedImage(let data, let mime, _):
                imageData = data
                mimeType = mime
            case .text:
                continue
            }
            guard !imageData.isEmpty else { continue }
            let messageId = turn.turnId.uuidString
            let ext = Self.extension(for: mimeType)
            let fileName = "\(messageId)_\(index).\(ext)"
            let directory = (imageDirectory as NSString).appendingPathComponent(turn.turnId.uuidString)
            do {
                try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: nil)
                let filePath = (directory as NSString).appendingPathComponent(fileName)
                try imageData.write(to: URL(fileURLWithPath: filePath))
                let relativePath = "\(scope.deviceUuid)/\(turn.turnId.uuidString)/\(fileName)"
                refs.append(ChatImageRef(messageId: messageId, relativePath: relativePath, mimeType: mimeType, isThumbnail: false))
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AIChatData] 图片落盘失败: \(error.localizedDescription)")
            }
            index += 1
        }
        return refs
    }

    private func insertMessage(db: FMDatabase,
                               id: String,
                               turnId: String,
                               sessionId: Int64,
                               role: String,
                               content: String,
                               imagePaths: [String],
                               responseId: String,
                               createdAt: Date,
                               sortOrder: Int) {
        let pathsData = (try? JSONSerialization.data(withJSONObject: imagePaths)) ?? Data()
        let pathsJSON = String(data: pathsData, encoding: .utf8) ?? "[]"
        do {
            try db.executeUpdate(
                "INSERT OR REPLACE INTO \(messageTable)(id, turn_id, session_id, user_id, device_uuid, role, content, image_paths, feedback, response_id, created_at, sort_order) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'none', ?, ?, ?)",
                values: [id, turnId, sessionId, scope.userId, scope.deviceUuid, role, content, pathsJSON, responseId, createdAt.timeIntervalSince1970, sortOrder]
            )
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[AIChatData] 消息写入失败: \(error.localizedDescription)")
        }
    }

    // MARK: - 读取

    func loadLatest(pageSize: Int) -> [ChatTurn] {
        loadTurns(turnIds: turnIds(before: nil, pageSize: pageSize))
    }

    func loadBefore(cursor: String, pageSize: Int) -> [ChatTurn] {
        guard let cursorTime = Double(cursor) else { return [] }
        return loadTurns(turnIds: turnIds(before: cursorTime, pageSize: pageSize))
    }

    func loadRecentMessages(limit: Int) -> [ChatTurn] {
        loadTurns(turnIds: turnIds(before: nil, pageSize: limit))
    }

    /// 按“最新 turn 优先”取 turn_id 列表，分页边界是 turn 级而不是 message 行级
    private func turnIds(before cursor: Double?, pageSize: Int) -> [String] {
        var ids: [String] = []
        queue.inDatabase { db in
            var sql = "SELECT turn_id, MAX(created_at) AS latest FROM \(messageTable) WHERE user_id = ? AND device_uuid = ?"
            var params: [Any] = [scope.userId, scope.deviceUuid]
            if let cursor = cursor {
                sql += " AND created_at < ?"
                params.append(cursor)
            }
            sql += " GROUP BY turn_id ORDER BY latest DESC LIMIT ?"
            params.append(max(1, pageSize))

            if let rs = try? db.executeQuery(sql, values: params) {
                while rs.next() {
                    if let turnId = rs.string(forColumn: "turn_id"), !turnId.isEmpty {
                        ids.append(turnId)
                    }
                }
                rs.close()
            }
        }
        return ids
    }

    private func loadTurns(turnIds: [String]) -> [ChatTurn] {
        guard !turnIds.isEmpty else { return [] }
        let placeholders = Array(repeating: "?", count: turnIds.count).joined(separator: ",")
        var turns: [ChatTurn] = []
        queue.inDatabase { db in
            let sql = """
                SELECT m.id, m.turn_id, m.session_id, s.device_session_id, m.role, m.content,
                       m.image_paths, m.feedback, m.response_id, m.created_at, m.sort_order
                FROM \(messageTable) m
                LEFT JOIN \(sessionTable) s ON s.id = m.session_id
                WHERE m.user_id = ? AND m.device_uuid = ? AND m.turn_id IN (\(placeholders))
                ORDER BY m.created_at ASC, m.sort_order ASC
            """
            var params: [Any] = [scope.userId, scope.deviceUuid]
            params.append(contentsOf: turnIds)

            var rows: [(turnId: String, sessionId: Int64, deviceSessionId: Int, role: String, content: String, imagePaths: [String], feedback: String, responseId: String, createdAt: Date, sortOrder: Int)] = []
            if let rs = try? db.executeQuery(sql, values: params) {
                while rs.next() {
                    let imageJSON = rs.string(forColumn: "image_paths") ?? "[]"
                    let paths = (try? JSONSerialization.jsonObject(with: Data(imageJSON.utf8))) as? [String] ?? []
                    rows.append((
                        turnId: rs.string(forColumn: "turn_id") ?? "",
                        sessionId: rs.longLongInt(forColumn: "session_id"),
                        deviceSessionId: Int(rs.int(forColumn: "device_session_id")),
                        role: rs.string(forColumn: "role") ?? "",
                        content: rs.string(forColumn: "content") ?? "",
                        imagePaths: paths,
                        feedback: rs.string(forColumn: "feedback") ?? "none",
                        responseId: rs.string(forColumn: "response_id") ?? "",
                        createdAt: Date(timeIntervalSince1970: rs.double(forColumn: "created_at")),
                        sortOrder: Int(rs.int(forColumn: "sort_order"))
                    ))
                }
                rs.close()
            }

            var grouped: [String: [Int]] = [:]
            for (index, row) in rows.enumerated() {
                grouped[row.turnId, default: []].append(index)
            }
            // 展示顺序按 turn 的时间从旧到新
            let turnIdsInDisplayOrder = grouped.keys.sorted { lhs, rhs in
                let left = rows[grouped[lhs]?.first ?? 0].createdAt
                let right = rows[grouped[rhs]?.first ?? 0].createdAt
                return left < right
            }
            for turnId in turnIdsInDisplayOrder {
                guard let indices = grouped[turnId], let firstIndex = indices.first else { continue }
                let sorted = indices.sorted { rows[$0].sortOrder < rows[$1].sortOrder }
                var userText = ""
                var assistantText = ""
                var responseId: String?
                var feedback = ChatFeedback.none
                var imageParts: [ChatContentPart] = []
                var createdAt = rows[firstIndex].createdAt
                for index in sorted {
                    let row = rows[index]
                    createdAt = row.createdAt
                    if row.role == "user" {
                        userText = row.content
                        for path in row.imagePaths {
                            if let imageData = self.readImage(at: path, mimeType: "image/jpeg") {
                                imageParts.append(.image(data: imageData, mimeType: "image/jpeg"))
                            }
                        }
                    } else if row.role == "assistant" {
                        assistantText = row.content
                        responseId = row.responseId.isEmpty ? nil : row.responseId
                        feedback = ChatFeedback(rawValue: row.feedback) ?? .none
                    }
                }
                guard let uuid = UUID(uuidString: rows[firstIndex].turnId) else { continue }
                var contentParts: [ChatContentPart] = []
                if !userText.isEmpty {
                    contentParts.append(.text(userText))
                }
                contentParts.append(contentsOf: imageParts)
                let deviceSessionId = UInt8(exactly: rows[firstIndex].deviceSessionId)
                let conversationId = deviceSessionId.map { String($0) } ?? "local-\(uuid.uuidString)"
                turns.append(ChatTurn(
                    turnId: uuid,
                    deviceSessionId: deviceSessionId,
                    conversationId: conversationId,
                    userContent: contentParts,
                    userText: userText,
                    assistantText: assistantText,
                    responseId: responseId,
                    feedback: feedback,
                    status: .committed,
                    toolCalls: [],
                    createdAt: createdAt
                ))
            }
            JLLogManager.logLevel(.DEBUG, content: "[AIChatData] 加载 \(turns.count) 轮 turnIds=\(turnIds.count)")
        }
        return turns
    }

    private func readImage(at relativePath: String, mimeType: String) -> Data? {
        let base = (Self.documentsDirectory as NSString).appendingPathComponent("AIChatImages")
        let fullPath = (base as NSString).appendingPathComponent("\(scope.userId)/\(relativePath)")
        return try? Data(contentsOf: URL(fileURLWithPath: fullPath))
    }

    // MARK: - 反馈 / 响应链

    func updateFeedback(messageId: String, feedback: ChatFeedback) {
        queue.inDatabase { db in
            do {
                try db.executeUpdate(
                    "UPDATE \(self.messageTable) SET feedback = ? WHERE id = ? AND user_id = ? AND device_uuid = ?",
                    values: [feedback.rawValue, messageId, self.scope.userId, self.scope.deviceUuid]
                )
                let changed = Int(db.changes)
                if changed > 0 {
                    JLLogManager.logLevel(.DEBUG, content: "[AIChatData] 反馈已写入 messageId=\(messageId) feedback=\(feedback.rawValue) rows=\(changed) userId=\(self.scope.userId) device=\(self.scope.deviceUuid)")
                } else {
                    JLLogManager.logLevel(.WARN, content: "[AIChatData] 反馈未匹配到数据库行 messageId=\(messageId) feedback=\(feedback.rawValue) userId=\(self.scope.userId) device=\(self.scope.deviceUuid)")
                }
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AIChatData] 反馈更新失败: \(error.localizedDescription) messageId=\(messageId)")
            }
        }
    }

    func saveResponseId(turnId: String, responseId: String) {
        queue.inDatabase { db in
            do {
                try db.executeUpdate(
                    "UPDATE \(self.messageTable) SET response_id = ? WHERE turn_id = ? AND role = 'assistant' AND user_id = ? AND device_uuid = ?",
                    values: [responseId, turnId, self.scope.userId, self.scope.deviceUuid]
                )
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AIChatData] 响应链保存失败: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - 删除 / 清理

    func deleteSession(_ sessionId: Int64) {
        queue.inTransaction { db, _ in
            var imagePaths: [String] = []
            if let rs = try? db.executeQuery(
                "SELECT image_paths FROM \(self.messageTable) WHERE session_id = ? AND user_id = ? AND device_uuid = ?",
                values: [sessionId, self.scope.userId, self.scope.deviceUuid]
            ) {
                while rs.next() {
                    let json = rs.string(forColumn: "image_paths") ?? "[]"
                    if let paths = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String] {
                        imagePaths.append(contentsOf: paths)
                    }
                }
                rs.close()
            }
            try? db.executeUpdate("DELETE FROM \(self.messageTable) WHERE session_id = ? AND user_id = ? AND device_uuid = ?", values: [sessionId, self.scope.userId, self.scope.deviceUuid])
            try? db.executeUpdate("DELETE FROM \(self.sessionTable) WHERE id = ? AND user_id = ? AND device_uuid = ?", values: [sessionId, self.scope.userId, self.scope.deviceUuid])
            self.removeImageFiles(paths: imagePaths)
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatData] 删除会话 sessionId=\(sessionId)")
    }

    /// 批量删除对话消息，并清理关联图片文件与空目录
    func deleteMessages(messageIds: [String]) {
        guard !messageIds.isEmpty else { return }
        let placeholders = messageIds.map { _ in "?" }.joined(separator: ", ")
        queue.inTransaction { db, _ in
            var imagePaths: [String] = []
            var turnIds: Set<String> = []
            if let rs = try? db.executeQuery(
                "SELECT turn_id, image_paths FROM \(self.messageTable) WHERE id IN (\(placeholders)) AND user_id = ? AND device_uuid = ?",
                values: messageIds + [self.scope.userId, self.scope.deviceUuid]
            ) {
                while rs.next() {
                    turnIds.insert(rs.string(forColumn: "turn_id") ?? "")
                    let json = rs.string(forColumn: "image_paths") ?? "[]"
                    if let paths = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String] {
                        imagePaths.append(contentsOf: paths)
                    }
                }
                rs.close()
            }
            try? db.executeUpdate(
                "DELETE FROM \(self.messageTable) WHERE id IN (\(placeholders)) AND user_id = ? AND device_uuid = ?",
                values: messageIds + [self.scope.userId, self.scope.deviceUuid]
            )
            self.removeImageFiles(paths: imagePaths)
            self.removeEmptyTurnDirectories(turnIds: turnIds)
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIChatData] 删除消息 count=\(messageIds.count)")
    }

    /// turn 下已无图片文件时清理其目录
    private func removeEmptyTurnDirectories(turnIds: Set<String>) {
        let base = (Self.documentsDirectory as NSString).appendingPathComponent("AIChatImages")
        for turnId in turnIds where !turnId.isEmpty {
            let turnDir = (base as NSString).appendingPathComponent("\(scope.userId)/\(scope.deviceUuid)/\(turnId)")
            guard let files = try? FileManager.default.contentsOfDirectory(atPath: turnDir), files.isEmpty else { continue }
            try? FileManager.default.removeItem(atPath: turnDir)
        }
    }

    func clearUserData() {
        queue.inTransaction { db, _ in
            try? db.executeUpdate("DELETE FROM \(self.messageTable) WHERE user_id = ?", values: [self.scope.userId])
            try? db.executeUpdate("DELETE FROM \(self.sessionTable) WHERE user_id = ?", values: [self.scope.userId])
        }
        removeDirectory("\(Self.documentsDirectory)/AIChatImages/\(scope.userId)")
        JLLogManager.logLevel(.DEBUG, content: "[AIChatData] 清理当前用户数据")
    }

    func clearDeviceData() {
        queue.inTransaction { db, _ in
            try? db.executeUpdate("DELETE FROM \(self.messageTable) WHERE user_id = ? AND device_uuid = ?", values: [self.scope.userId, self.scope.deviceUuid])
            try? db.executeUpdate("DELETE FROM \(self.sessionTable) WHERE user_id = ? AND device_uuid = ?", values: [self.scope.userId, self.scope.deviceUuid])
        }
        removeDirectory(imageDirectory)
        JLLogManager.logLevel(.DEBUG, content: "[AIChatData] 清理当前设备数据")
    }

    // MARK: - 文件清理

    private func removeImageFiles(paths: [String]) {
        let base = (Self.documentsDirectory as NSString).appendingPathComponent("AIChatImages")
        for path in paths {
            let fullPath = (base as NSString).appendingPathComponent("\(scope.userId)/\(path)")
            try? FileManager.default.removeItem(atPath: fullPath)
        }
    }

    private func removeDirectory(_ path: String) {
        try? FileManager.default.removeItem(atPath: path)
    }

    // MARK: - 工具

    private static func `extension`(for mimeType: String) -> String {
        switch mimeType.lowercased() {
        case "image/png":
            return "png"
        case "image/webp":
            return "webp"
        default:
            return "jpg"
        }
    }
}
