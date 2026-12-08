//
//  FaceToFaceDataManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import FMDB
import JLLogHelper

/// 面对面翻译数据持久化管理器（按用户隔离）
///
/// 参照 `TranslationDataManager` 的结构实现，音频统一以 PCM 落库。
final class FaceToFaceDataManager {

    static let shared = FaceToFaceDataManager()

    private let queue: FMDatabaseQueue
    private let sessionTable = "f2f_sessions"
    private let messageTable = "f2f_messages"

    private let lock = NSLock()
    private var _sessions: [FaceToFaceSession] = []

    private var currentUserId: Int64 {
        // 与设备库/其它业务保持一致，使用统一缓存的当前用户 ID
        return DeviceDatabaseManager.shared.currentUserId ?? 0
    }

    var allSessions: [FaceToFaceSession] {
        lock.lock()
        defer { lock.unlock() }
        return _sessions
    }

    // MARK: - Init

    private init() {
        let dbPath = FaceToFaceDataManager.databasePath()
        guard let q = FMDatabaseQueue(path: dbPath) else {
            fatalError("FaceToFaceDataManager: 无法创建数据库队列")
        }
        self.queue = q
        createTablesIfNeeded()
        loadSessions()
        JLLogManager.logLevel(.DEBUG, content: "FaceToFaceDataManager 初始化完成: \(dbPath)")
    }

    private static func databasePath() -> String {
        let documents = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first
        let fileName = "jl_f2f_translation.db"
        if let documents = documents {
            return (documents as NSString).appendingPathComponent(fileName)
        }
        return fileName
    }

    // MARK: - 建表

    private func createTablesIfNeeded() {
        queue.inDatabase { db in
            let sessionSQL = """
                CREATE TABLE IF NOT EXISTS \(self.sessionTable) (
                    session_id TEXT PRIMARY KEY NOT NULL,
                    user_id    INTEGER NOT NULL DEFAULT 0,
                    created_at REAL NOT NULL
                );
            """
            let messageSQL = """
                CREATE TABLE IF NOT EXISTS \(self.messageTable) (
                    message_id   TEXT PRIMARY KEY NOT NULL,
                    session_id   TEXT NOT NULL,
                    user_id      INTEGER NOT NULL DEFAULT 0,
                    speaker      INTEGER NOT NULL DEFAULT 0,
                    source_lang  TEXT NOT NULL DEFAULT '',
                    target_lang  TEXT NOT NULL DEFAULT '',
                    source_text  TEXT DEFAULT '',
                    target_text  TEXT DEFAULT '',
                    source_audio BLOB,
                    target_audio BLOB,
                    timestamp    REAL NOT NULL,
                    sort_order   INTEGER NOT NULL DEFAULT 0,
                    is_completed INTEGER NOT NULL DEFAULT 0,
                    FOREIGN KEY (session_id) REFERENCES \(self.sessionTable)(session_id)
                );
            """
            let indexSQL = """
                CREATE INDEX IF NOT EXISTS idx_f2f_message_session
                ON \(self.messageTable)(session_id, sort_order);
            """
            if !db.executeStatements("\(sessionSQL);\(messageSQL);\(indexSQL)") {
                JLLogManager.logLevel(.ERROR, content: "FaceToFaceDataManager 建表失败: \(db.lastErrorMessage())")
            }
        }
    }

    // MARK: - 会话

    @discardableResult
    func createSession() -> FaceToFaceSession {
        // 仅先在内存创建会话；第一条消息定稿时才把会话写入 DB，
        // 避免“进入页面后没有任何对话”也产生会话记录。
        let session = FaceToFaceSession(id: UUID().uuidString)
        lock.lock()
        _sessions.append(session)
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "[F2FData] 创建内存会话 sessionId=\(session.id)")
        return session
    }

    // MARK: - 消息（实时内存态 → 定稿落库）

    /// 开始一条实时消息（仅内存，不定稿不落库）
    @discardableResult
    func startMessage(sessionId: String, speaker: FaceToFaceSpeaker, sourceLang: String, targetLang: String) -> FaceToFaceMessage? {
        lock.lock()
        guard let sessionIdx = _sessions.firstIndex(where: { $0.id == sessionId }) else {
            lock.unlock()
            return nil
        }
        let message = FaceToFaceMessage(
            id: UUID().uuidString,
            speaker: speaker,
            sourceLang: sourceLang,
            targetLang: targetLang,
            sourceText: "",
            targetText: "",
            sourceAudio: Data(),
            targetAudio: Data(),
            timestamp: Date(),
            isCompleted: false,
            sortOrder: _sessions[sessionIdx].messages.count
        )
        _sessions[sessionIdx].messages.append(message)
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "[F2FData] 开始实时消息 sessionId=\(sessionId) messageId=\(message.id) speaker=\(speaker.rawValue)")
        return message
    }

    /// 更新实时消息的原文/译文（仅内存）
    func updateLiveMessage(sessionId: String, messageId: String, sourceText: String, targetText: String) {
        lock.lock()
        guard let sessionIdx = _sessions.firstIndex(where: { $0.id == sessionId }),
              let msgIdx = _sessions[sessionIdx].messages.firstIndex(where: { $0.id == messageId }) else {
            lock.unlock()
            return
        }
        _sessions[sessionIdx].messages[msgIdx].sourceText = sourceText
        _sessions[sessionIdx].messages[msgIdx].targetText = targetText
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "[F2FData] 更新实时消息 messageId=\(messageId) src=\(String(sourceText.prefix(30))) tgt=\(String(targetText.prefix(30)))")
    }

    /// 更新实时消息的原文（仅内存）
    func updateLiveMessageSource(sessionId: String, messageId: String, sourceText: String) {
        lock.lock()
        guard let sessionIdx = _sessions.firstIndex(where: { $0.id == sessionId }),
              let msgIdx = _sessions[sessionIdx].messages.firstIndex(where: { $0.id == messageId }) else {
            lock.unlock()
            return
        }
        _sessions[sessionIdx].messages[msgIdx].sourceText = sourceText
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "[F2FData] 更新原文 messageId=\(messageId) src=\(String(sourceText.prefix(40)))")
    }

    /// 更新实时消息的译文（仅内存）
    func updateLiveMessageTarget(sessionId: String, messageId: String, targetText: String) {
        lock.lock()
        guard let sessionIdx = _sessions.firstIndex(where: { $0.id == sessionId }),
              let msgIdx = _sessions[sessionIdx].messages.firstIndex(where: { $0.id == messageId }) else {
            lock.unlock()
            return
        }
        _sessions[sessionIdx].messages[msgIdx].targetText = targetText
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "[F2FData] 更新译文 messageId=\(messageId) tgt=\(String(targetText.prefix(40)))")
    }

    /// 定稿当前消息并写入 DB（空消息不落库）
    @discardableResult
    func finalizeMessage(sessionId: String, messageId: String, sourceAudio: Data, targetAudio: Data) -> Bool {
        lock.lock()
        guard let sessionIdx = _sessions.firstIndex(where: { $0.id == sessionId }),
              let msgIdx = _sessions[sessionIdx].messages.firstIndex(where: { $0.id == messageId }) else {
            lock.unlock()
            return false
        }

        if _sessions[sessionIdx].messages[msgIdx].isEmpty {
            _sessions[sessionIdx].messages.remove(at: msgIdx)
            lock.unlock()
            JLLogManager.logLevel(.DEBUG, content: "[F2FData] 空消息不落库 messageId=\(messageId)")
            return false
        }

        _sessions[sessionIdx].messages[msgIdx].sourceAudio = sourceAudio
        _sessions[sessionIdx].messages[msgIdx].targetAudio = targetAudio
        _sessions[sessionIdx].messages[msgIdx].isCompleted = true

        let completed = _sessions[sessionIdx].messages[msgIdx]
        let sortOrder = completed.sortOrder
        lock.unlock()

        queue.inDatabase { db in
            // 会话首条消息定稿时，确保会话行已存在
            let sessionSQL = "INSERT OR IGNORE INTO \(self.sessionTable) (session_id, user_id, created_at) VALUES (?, ?, ?)"
            do {
                try db.executeUpdate(sessionSQL, values: [sessionId, self.currentUserId, completed.timestamp.timeIntervalSince1970])
            } catch {
                JLLogManager.logLevel(.ERROR, content: "FaceToFaceDataManager 会话落库失败: \(error.localizedDescription)")
            }

            let sql = """
                INSERT INTO \(self.messageTable)
                (message_id, session_id, user_id, speaker, source_lang, target_lang, source_text, target_text, source_audio, target_audio, timestamp, sort_order, is_completed)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 1)
            """
            do {
                try db.executeUpdate(sql, values: [
                    completed.id, sessionId, self.currentUserId, completed.speaker.rawValue,
                    completed.sourceLang, completed.targetLang, completed.sourceText, completed.targetText,
                    completed.sourceAudio, completed.targetAudio, completed.timestamp.timeIntervalSince1970, sortOrder
                ])
            } catch {
                JLLogManager.logLevel(.ERROR, content: "FaceToFaceDataManager 定稿失败: \(error.localizedDescription)")
            }
        }
        JLLogManager.logLevel(.DEBUG, content: "[F2FData] 定稿并落库 messageId=\(completed.id) srcAudio=\(sourceAudio.count)bytes tgtAudio=\(targetAudio.count)bytes sort=\(sortOrder)")
        return true
    }

    /// 取消/空内容：移除实时消息（不落库）
    func removeLiveMessage(sessionId: String, messageId: String) {
        lock.lock()
        guard let sessionIdx = _sessions.firstIndex(where: { $0.id == sessionId }),
              let msgIdx = _sessions[sessionIdx].messages.firstIndex(where: { $0.id == messageId }) else {
            lock.unlock()
            return
        }
        _sessions[sessionIdx].messages.remove(at: msgIdx)
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "[F2FData] 移除实时消息 sessionId=\(sessionId) messageId=\(messageId)")
    }

    /// 查询指定会话的消息（按 sortOrder 升序）
    func messages(in sessionId: String) -> [FaceToFaceMessage] {
        lock.lock()
        defer { lock.unlock() }
        guard let session = _sessions.first(where: { $0.id == sessionId }) else { return [] }
        return session.messages.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// 空白会话从内存和 DB 删除
    func removeSessionIfEmpty(sessionId: String) {
        lock.lock()
        guard let idx = _sessions.firstIndex(where: { $0.id == sessionId }),
              _sessions[idx].isEmpty else {
            lock.unlock()
            return
        }
        _sessions.remove(at: idx)
        lock.unlock()

        let userId = currentUserId
        queue.inDatabase { db in
            do {
                try db.executeUpdate("DELETE FROM \(self.messageTable) WHERE session_id = ?", values: [sessionId])
                try db.executeUpdate("DELETE FROM \(self.sessionTable) WHERE session_id = ? AND user_id = ?", values: [sessionId, userId])
            } catch {
                JLLogManager.logLevel(.ERROR, content: "FaceToFaceDataManager 删除空白会话失败: \(error.localizedDescription)")
            }
        }
        JLLogManager.logLevel(.DEBUG, content: "[F2FData] 删除空白会话 sessionId=\(sessionId)")
    }

    /// 清空当前用户所有数据
    func clear() {
        lock.lock()
        _sessions.removeAll()
        lock.unlock()

        let userId = currentUserId
        queue.inDatabase { db in
            do {
                try db.executeUpdate(
                    "DELETE FROM \(self.messageTable) WHERE session_id IN (SELECT session_id FROM \(self.sessionTable) WHERE user_id = ?)",
                    values: [userId]
                )
                try db.executeUpdate("DELETE FROM \(self.sessionTable) WHERE user_id = ?", values: [userId])
            } catch {
                JLLogManager.logLevel(.ERROR, content: "FaceToFaceDataManager 清空失败: \(error.localizedDescription)")
            }
        }
        JLLogManager.logLevel(.DEBUG, content: "[F2FData] 清空当前用户数据 userId=\(userId)")
    }

    /// 删除指定会话（历史列表编辑删除用）
    func deleteSessions(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        lock.lock()
        _sessions.removeAll { ids.contains($0.id) }
        lock.unlock()

        queue.inDatabase { db in
            do {
                for sid in ids {
                    try db.executeUpdate("DELETE FROM \(self.messageTable) WHERE session_id = ?", values: [sid])
                    try db.executeUpdate("DELETE FROM \(self.sessionTable) WHERE session_id = ?", values: [sid])
                }
                JLLogManager.logLevel(.DEBUG, content: "FaceToFaceDataManager 删除 \(ids.count) 个会话")
            } catch {
                JLLogManager.logLevel(.ERROR, content: "FaceToFaceDataManager 删除会话失败: \(error.localizedDescription)")
            }
        }
    }

    /// 用户切换时重新加载当前用户会话
    func reloadForUserChange() {
        lock.lock()
        _sessions.removeAll()
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "[F2FData] 用户切换，重新加载会话 userId=\(currentUserId)")
        loadSessions()
    }

    /// 重新加载当前用户的会话（历史列表使用）
    func reload() {
        loadSessions()
    }

    /// 按 sessionId 查询单个会话（播放详情页使用）
    func session(with id: String) -> FaceToFaceSession? {
        lock.lock()
        defer { lock.unlock() }
        return _sessions.first { $0.id == id }
    }

    // MARK: - Private

    private func loadSessions() {
        let userId = currentUserId
        var sessions: [FaceToFaceSession] = []
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT session_id, created_at FROM \(self.sessionTable) WHERE user_id = ? ORDER BY created_at ASC",
                    values: [userId]
                )
                var sessionIds: [(String, Date)] = []
                while rs.next() {
                    if let sid = rs.string(forColumn: "session_id") {
                        let createdAt = Date(timeIntervalSince1970: rs.double(forColumn: "created_at"))
                        sessionIds.append((sid, createdAt))
                    }
                }
                rs.close()

                for item in sessionIds {
                    var session = FaceToFaceSession(id: item.0, createdAt: item.1)
                    let msgRS = try db.executeQuery(
                        "SELECT message_id, speaker, source_lang, target_lang, source_text, target_text, source_audio, target_audio, timestamp, is_completed, sort_order FROM \(self.messageTable) WHERE session_id = ? ORDER BY sort_order ASC",
                        values: [item.0]
                    )
                    while msgRS.next() {
                        let message = FaceToFaceMessage(
                            id: msgRS.string(forColumn: "message_id") ?? "",
                            speaker: FaceToFaceSpeaker(rawValue: Int(msgRS.int(forColumn: "speaker"))) ?? .phone,
                            sourceLang: msgRS.string(forColumn: "source_lang") ?? "",
                            targetLang: msgRS.string(forColumn: "target_lang") ?? "",
                            sourceText: msgRS.string(forColumn: "source_text") ?? "",
                            targetText: msgRS.string(forColumn: "target_text") ?? "",
                            sourceAudio: msgRS.data(forColumn: "source_audio") ?? Data(),
                            targetAudio: msgRS.data(forColumn: "target_audio") ?? Data(),
                            timestamp: Date(timeIntervalSince1970: msgRS.double(forColumn: "timestamp")),
                            isCompleted: msgRS.int(forColumn: "is_completed") == 1,
                            sortOrder: Int(msgRS.int(forColumn: "sort_order"))
                        )
                        session.messages.append(message)
                    }
                    msgRS.close()
                    sessions.append(session)
                }
            } catch {
                JLLogManager.logLevel(.ERROR, content: "FaceToFaceDataManager 加载失败: \(error.localizedDescription)")
            }
        }

        lock.lock()
        _sessions = sessions
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "[F2FData] 加载 \(sessions.count) 个会话 userId=\(userId)")
    }
}
