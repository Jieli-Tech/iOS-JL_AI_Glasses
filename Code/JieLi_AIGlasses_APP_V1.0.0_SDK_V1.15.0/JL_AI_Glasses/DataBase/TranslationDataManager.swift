//
//  TranslationDataManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/11.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import FMDB
import JLLogHelper

/// 翻译数据持久化管理器（按用户隔离）
///
/// 每个翻译记录关联一个 user_id，不同用户登录后只看到自己的翻译历史。
final class TranslationDataManager {

    static let shared = TranslationDataManager()

    private let queue: FMDatabaseQueue
    private let sessionTable = "translation_sessions"
    private let recordTable = "translation_records"

    // MARK: - 当前用户

    private var currentUserId: Int64 {
        // 与设备库/其它业务保持一致，使用统一缓存的当前用户 ID
        return DeviceDatabaseManager.shared.currentUserId ?? 0
    }

    // MARK: - 内存缓存

    private let lock = NSLock()
    private var _sessions: [TranslationSession] = []

    var allSessions: [TranslationSession] {
        lock.lock()
        defer { lock.unlock() }
        return _sessions
    }

    // MARK: - Init

    private init() {
        let dbPath = TranslationDataManager.databasePath()
        guard let q = FMDatabaseQueue(path: dbPath) else {
            fatalError("TranslationDataManager: 无法创建数据库队列")
        }
        self.queue = q
        createTablesIfNeeded()
        JLLogManager.logLevel(.DEBUG, content: "TranslationDataManager 初始化完成: \(dbPath)")
    }

    private static func databasePath() -> String {
        let documents = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first!
        return (documents as NSString).appendingPathComponent("jl_translation.db")
    }

    // MARK: - 建表

    private func createTablesIfNeeded() {
        queue.inDatabase { db in
            let sessionSQL = """
                CREATE TABLE IF NOT EXISTS \(self.sessionTable) (
                    session_id   TEXT PRIMARY KEY NOT NULL,
                    user_id      INTEGER NOT NULL DEFAULT 0,
                    created_at   REAL NOT NULL
                );
            """
            let recordSQL = """
                CREATE TABLE IF NOT EXISTS \(self.recordTable) (
                    record_id    TEXT PRIMARY KEY NOT NULL,
                    session_id   TEXT NOT NULL,
                    source_text  TEXT DEFAULT '',
                    target_text  TEXT DEFAULT '',
                    target_audio BLOB,
                    timestamp    REAL NOT NULL,
                    is_completed INTEGER NOT NULL DEFAULT 0,
                    sort_order   INTEGER NOT NULL DEFAULT 0,
                    FOREIGN KEY (session_id) REFERENCES \(self.sessionTable)(session_id)
                );
            """
            let indexSQL = """
                CREATE INDEX IF NOT EXISTS idx_record_session
                ON \(self.recordTable)(session_id, sort_order);
            """
            if !db.executeStatements("\(sessionSQL);\(recordSQL);\(indexSQL)") {
                JLLogManager.logLevel(.ERROR, content: "TranslationDataManager 建表失败: \(db.lastErrorMessage())")
            }
        }
    }

    // MARK: - Public

    /// 创建新会话
    @discardableResult
    func createSession() -> TranslationSession {
        // 仅先在内存创建会话；第一条记录定稿时才写 DB，
        // 避免没有识别出原文/译文的空白会话也被记录。
        let session = TranslationSession(id: UUID().uuidString)
        lock.lock()
        _sessions.append(session)
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "TranslationDataManager 创建内存会话: \(session.id), 当前共\(_sessions.count)个session")
        return session
    }

    /// 更新当前会话的实时原文（仅内存）
    func updateCurrentSource(sessionId: String, text: String) {
        lock.lock()
        guard let idx = _sessions.firstIndex(where: { $0.id == sessionId }) else {
            lock.unlock()
            return
        }
        _sessions[idx].currentSource = text
        lock.unlock()
    }

    /// 更新当前会话的实时译文（仅内存）
    func updateCurrentTarget(sessionId: String, text: String, isDefinite: Bool) {
        lock.lock()
        guard let idx = _sessions.firstIndex(where: { $0.id == sessionId }) else {
            lock.unlock()
            return
        }
        _sessions[idx].currentTarget = text
        _sessions[idx].isCurrentDefinite = isDefinite
        lock.unlock()
    }

    /// 归档当前句并持久化
    func finalizeCurrent(sessionId: String, ttsAudio: Data) {
        lock.lock()
        guard let idx = _sessions.firstIndex(where: { $0.id == sessionId }),
              let record = _sessions[idx].finalizeCurrent(ttsAudio: ttsAudio) else {
            lock.unlock()
            return
        }
        let sortOrder = _sessions[idx].records.count
        lock.unlock()

        queue.inDatabase { db in
            // 首条记录定稿时，确保会话行已存在
            let sessionSQL = "INSERT OR IGNORE INTO \(self.sessionTable) (session_id, user_id, created_at) VALUES (?, ?, ?)"
            do {
                try db.executeUpdate(sessionSQL, values: [sessionId, self.currentUserId, record.timestamp.timeIntervalSince1970])
            } catch {
                JLLogManager.logLevel(.ERROR, content: "TranslationDataManager 会话落库失败: \(error.localizedDescription)")
            }

            let sql = """
                INSERT INTO \(self.recordTable)
                (record_id, session_id, source_text, target_text, target_audio, timestamp, is_completed, sort_order)
                VALUES (?, ?, ?, ?, ?, ?, 1, ?)
            """
            do {
                try db.executeUpdate(sql, values: [
                    record.id, sessionId,
                    record.sourceText, record.targetText,
                    record.targetAudio, record.timestamp.timeIntervalSince1970,
                    sortOrder
                ])
            } catch {
                JLLogManager.logLevel(.ERROR, content: "TranslationDataManager 归档失败: \(error.localizedDescription)")
            }
        }
    }

    /// 如果是空白会话则从内存和 DB 中删除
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
                try db.executeUpdate(
                    "DELETE FROM \(self.recordTable) WHERE session_id = ?",
                    values: [sessionId]
                )
                try db.executeUpdate(
                    "DELETE FROM \(self.sessionTable) WHERE session_id = ? AND user_id = ?",
                    values: [sessionId, userId]
                )
            } catch {
                JLLogManager.logLevel(.ERROR, content: "TranslationDataManager 删除空白会话失败: \(error.localizedDescription)")
            }
        }
        JLLogManager.logLevel(.DEBUG, content: "TranslationDataManager 已删除空白会话: \(sessionId)")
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
                    "DELETE FROM \(self.recordTable) WHERE session_id IN (SELECT session_id FROM \(self.sessionTable) WHERE user_id = ?)",
                    values: [userId]
                )
                try db.executeUpdate(
                    "DELETE FROM \(self.sessionTable) WHERE user_id = ?",
                    values: [userId]
                )
            } catch {
                JLLogManager.logLevel(.ERROR, content: "TranslationDataManager 清空失败: \(error.localizedDescription)")
            }
        }
        JLLogManager.logLevel(.DEBUG, content: "TranslationDataManager 已清空 user_id=\(userId)")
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
                    try db.executeUpdate("DELETE FROM \(self.recordTable) WHERE session_id = ?", values: [sid])
                    try db.executeUpdate("DELETE FROM \(self.sessionTable) WHERE session_id = ?", values: [sid])
                }
                JLLogManager.logLevel(.DEBUG, content: "TranslationDataManager 删除 \(ids.count) 个会话")
            } catch {
                JLLogManager.logLevel(.ERROR, content: "TranslationDataManager 删除会话失败: \(error.localizedDescription)")
            }
        }
    }

    /// 用户切换时清空当前会话
    func reloadForUserChange() {
        lock.lock()
        _sessions.removeAll()
        lock.unlock()
    }

    /// 重新加载当前用户的会话（历史列表使用）
    func reload() {
        loadSessions()
    }

    /// 按 sessionId 查询单个会话（播放详情页使用）
    func session(with id: String) -> TranslationSession? {
        lock.lock()
        defer { lock.unlock() }
        return _sessions.first { $0.id == id }
    }

    // MARK: - Private

    private func loadSessions() {
        let userId = currentUserId
        var sessions: [TranslationSession] = []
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
                    var session = TranslationSession(id: item.0, createdAt: item.1)
                    let recordRS = try db.executeQuery(
                        "SELECT record_id, source_text, target_text, target_audio, timestamp FROM \(self.recordTable) WHERE session_id = ? ORDER BY sort_order ASC",
                        values: [item.0]
                    )
                    while recordRS.next() {
                        let record = TranslationRecord(
                            id: recordRS.string(forColumn: "record_id") ?? "",
                            sourceText: recordRS.string(forColumn: "source_text") ?? "",
                            targetText: recordRS.string(forColumn: "target_text") ?? "",
                            targetAudio: recordRS.data(forColumn: "target_audio") ?? Data(),
                            timestamp: Date(timeIntervalSince1970: recordRS.double(forColumn: "timestamp")),
                            isCompleted: recordRS.int(forColumn: "is_completed") == 1
                        )
                        session.appendRecord(record)
                    }
                    recordRS.close()
                    sessions.append(session)
                }
            } catch {
                JLLogManager.logLevel(.ERROR, content: "TranslationDataManager 加载失败: \(error.localizedDescription)")
            }
        }

        lock.lock()
        _sessions = sessions
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "TranslationDataManager 加载 \(sessions.count) 个会话, user_id=\(userId)")
    }
}
