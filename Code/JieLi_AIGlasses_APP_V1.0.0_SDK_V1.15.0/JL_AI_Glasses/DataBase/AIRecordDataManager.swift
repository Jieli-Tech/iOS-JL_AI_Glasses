//
//  AIRecordDataManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/24.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import FMDB
import JLLogHelper

/// AI 录音记录错误
enum AIRecordError: Error {
    case itemNotFound
    case nameEmpty
    case nameConflict
}

/// AI 录音统一持久化管理器（按用户隔离）
///
/// 统一管理两个业务域：
/// 1. 录音列表项 `ai_record_items`；
/// 2. 识别结果 `recognition_sessions` / `recognition_segments`。
final class AIRecordDataManager {

    static let shared = AIRecordDataManager()

    private let queue: FMDatabaseQueue
    private let itemTable = "ai_record_items"
    private let sessionTable = "recognition_sessions"
    private let segmentTable = "recognition_segments"

    private let lock = NSLock()
    private var _items: [AITranslateRecordItem] = []
    private var _sessions: [RecognitionSession] = []

    // MARK: - 缓存

    var allItems: [AITranslateRecordItem] {
        lock.lock()
        defer { lock.unlock() }
        return _items
    }

    var allRecognitionSessions: [RecognitionSession] {
        lock.lock()
        defer { lock.unlock() }
        return _sessions
    }

    private var currentUserId: Int64 {
        DeviceDatabaseManager.shared.currentUserId ?? 0
    }

    // MARK: - 路径工具

    private static var documentsDirectory: String {
        NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first ?? NSTemporaryDirectory()
    }

    /// 存相对文件名时按目录重组；旧数据为绝对路径时直接使用，兼容迁移
    static func absolutePath(forStored stored: String, base: String) -> String {
        guard !stored.isEmpty else { return "" }
        if stored.hasPrefix("/") { return stored }
        return (base as NSString).appendingPathComponent(stored)
    }

    private static func recordingAudioDirectory(userId: Int64) -> String {
        (documentsDirectory as NSString).appendingPathComponent("RecordingAudio/\(userId)")
    }

    private static func recognitionAudioDirectory(userId: Int64) -> String {
        (documentsDirectory as NSString).appendingPathComponent("RecognitionAudio/\(userId)")
    }

    // MARK: - Init

    private init() {
        let dbPath = AIRecordDataManager.databasePath()
        guard let q = FMDatabaseQueue(path: dbPath) else {
            fatalError("AIRecordDataManager: 无法创建数据库队列")
        }
        self.queue = q
        createTablesIfNeeded()
        loadItems()
        loadSessions()
        JLLogManager.logLevel(.DEBUG, content: "[AIRecordData] 初始化完成: \(dbPath)")
    }

    private static func databasePath() -> String {
        let documents = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first
        let fileName = "jl_ai_record.db"
        if let documents = documents {
            return (documents as NSString).appendingPathComponent(fileName)
        }
        return fileName
    }

    // MARK: - 建表

    private func createTablesIfNeeded() {
        queue.inDatabase { db in
            let itemSQL = """
                CREATE TABLE IF NOT EXISTS \(self.itemTable) (
                    id             TEXT PRIMARY KEY NOT NULL,
                    user_id        INTEGER NOT NULL DEFAULT 0,
                    device_uuid    TEXT DEFAULT '',
                    file_cluster   INTEGER NOT NULL DEFAULT 0,
                    title          TEXT DEFAULT '',
                    date           TEXT DEFAULT '',
                    time           TEXT DEFAULT '',
                    type           INTEGER NOT NULL DEFAULT 0,
                    is_transcribed INTEGER NOT NULL DEFAULT 0,
                    audio_path     TEXT DEFAULT '',
                    recognition_session_id TEXT DEFAULT '',
                    created_at     REAL NOT NULL
                );
            """
            let itemIndexSQL = """
                CREATE INDEX IF NOT EXISTS idx_ai_record_user
                ON \(self.itemTable)(user_id, created_at DESC);
            """
            let sessionSQL = """
                CREATE TABLE IF NOT EXISTS \(self.sessionTable) (
                    session_id      TEXT PRIMARY KEY NOT NULL,
                    user_id         INTEGER NOT NULL DEFAULT 0,
                    mode            TEXT NOT NULL,
                    title           TEXT DEFAULT '',
                    source_lang     TEXT DEFAULT '',
                    target_lang     TEXT DEFAULT '',
                    audio_file_path TEXT DEFAULT '',
                    duration_ms     INTEGER NOT NULL DEFAULT 0,
                    created_at      REAL NOT NULL,
                    record_item_id  TEXT DEFAULT ''
                );
            """
            let segmentSQL = """
                CREATE TABLE IF NOT EXISTS \(self.segmentTable) (
                    segment_id      TEXT PRIMARY KEY NOT NULL,
                    session_id      TEXT NOT NULL,
                    user_id         INTEGER NOT NULL DEFAULT 0,
                    sort_order      INTEGER NOT NULL DEFAULT 0,
                    start_ms        INTEGER NOT NULL DEFAULT 0,
                    end_ms          INTEGER NOT NULL DEFAULT 0,
                    source_text     TEXT DEFAULT '',
                    target_text     TEXT DEFAULT '',
                    speaker         TEXT DEFAULT '',
                    has_translation INTEGER NOT NULL DEFAULT 0,
                    target_audio    BLOB,
                    is_final        INTEGER NOT NULL DEFAULT 0,
                    created_at      REAL NOT NULL,
                    FOREIGN KEY (session_id) REFERENCES \(self.sessionTable)(session_id)
                );
            """
            let sessionIndexSQL = """
                CREATE INDEX IF NOT EXISTS idx_recognition_session_user
                ON \(self.sessionTable)(user_id, created_at DESC);
            """
            let segmentIndexSQL = """
                CREATE INDEX IF NOT EXISTS idx_recognition_segment_session
                ON \(self.segmentTable)(user_id, session_id, sort_order);
            """
            let allSQL = [itemSQL, itemIndexSQL, sessionSQL, segmentSQL, sessionIndexSQL, segmentIndexSQL].joined(separator: ";")
            if !db.executeStatements(allSQL) {
                JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 建表失败: \(db.lastErrorMessage())")
            }
        }

        ensureColumnExists("recognition_session_id", in: itemTable, definition: "TEXT DEFAULT ''")
        ensureColumnExists("device_uuid", in: itemTable, definition: "TEXT DEFAULT ''")
        ensureColumnExists("file_cluster", in: itemTable, definition: "INTEGER NOT NULL DEFAULT 0")
        ensureColumnExists("record_item_id", in: sessionTable, definition: "TEXT DEFAULT ''")
    }

    /// 老库幂等迁移：列不存在时 ALTER 添加
    private func ensureColumnExists(_ column: String, in table: String, definition: String) {
        queue.inDatabase { db in
            var exists = false
            do {
                let rs = try db.executeQuery("PRAGMA table_info(\(table))", values: [])
                while rs.next() {
                    if rs.string(forColumn: "name") == column {
                        exists = true
                        break
                    }
                }
                rs.close()
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 读取表结构失败: \(error.localizedDescription)")
            }
            guard !exists else { return }
            do {
                try db.executeUpdate("ALTER TABLE \(table) ADD COLUMN \(column) \(definition)", values: [])
                JLLogManager.logLevel(.DEBUG, content: "[AIRecordData] 已迁移列 \(table).\(column)")
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 迁移列失败: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - 录音列表项

    @discardableResult
    func loadItems() -> [AITranslateRecordItem] {
        let userId = currentUserId
        var items: [AITranslateRecordItem] = []
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT id, device_uuid, file_cluster, title, date, time, type, is_transcribed, audio_path, recognition_session_id FROM \(self.itemTable) WHERE user_id = ? ORDER BY created_at DESC, id DESC",
                    values: [userId]
                )
                while rs.next() {
                    let storedPath = rs.string(forColumn: "audio_path") ?? ""
                    var audioURL: URL?
                    if !storedPath.isEmpty {
                        let absolute = Self.absolutePath(forStored: storedPath, base: Self.recordingAudioDirectory(userId: userId))
                        if FileManager.default.fileExists(atPath: absolute) {
                            audioURL = URL(fileURLWithPath: absolute)
                        }
                    }
                    let item = AITranslateRecordItem(
                        id: rs.string(forColumn: "id") ?? UUID().uuidString,
                        title: rs.string(forColumn: "title") ?? "",
                        date: rs.string(forColumn: "date") ?? "",
                        time: rs.string(forColumn: "time") ?? "",
                        type: AITranslateRecordType(rawValue: Int(rs.int(forColumn: "type"))) ?? .onSite,
                        isTranscribed: rs.int(forColumn: "is_transcribed") == 1,
                        audioURL: audioURL,
                        recognitionSessionId: rs.string(forColumn: "recognition_session_id") ?? "",
                        deviceUUID: rs.string(forColumn: "device_uuid") ?? "",
                        fileCluster: UInt32(rs.longLongInt(forColumn: "file_cluster"))
                    )
                    items.append(item)
                }
                rs.close()
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 加载列表失败: \(error.localizedDescription)")
            }
        }

        lock.lock()
        _items = items
        lock.unlock()
        return items
    }

    func reload() {
        loadItems()
    }

    // MARK: - 插入设备端录音

    @discardableResult
    func insertDeviceRecording(
        deviceFile: DeviceAudioFile,
        title: String,
        audioRelativePath: String,
        recordType: AITranslateRecordType = .onSite,
        creationDate: Date? = nil
    ) -> AITranslateRecordItem? {
        let userId = currentUserId
        let now = creationDate ?? Date()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd"
        let date = formatter.string(from: now)
        formatter.dateFormat = "HH:mm"
        let time = formatter.string(from: now)

        let item = AITranslateRecordItem(
            id: UUID().uuidString,
            title: title,
            date: date,
            time: time,
            type: recordType,
            isTranscribed: false,
            audioURL: nil,
            deviceUUID: deviceFile.deviceUUID,
            fileCluster: deviceFile.fileClus
        )

        queue.inDatabase { db in
            do {
                try db.executeUpdate(
                    "INSERT OR REPLACE INTO \(self.itemTable) (id, user_id, device_uuid, file_cluster, title, date, time, type, is_transcribed, audio_path, recognition_session_id, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    values: [
                        item.id,
                        userId,
                        deviceFile.deviceUUID,
                        deviceFile.fileClus,
                        title,
                        date,
                        time,
                        item.type.rawValue,
                        0,
                        audioRelativePath,
                        "",
                        now.timeIntervalSince1970
                    ]
                )
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 插入设备录音失败: \(error.localizedDescription)")
            }
        }

        let absolute = Self.absolutePath(forStored: audioRelativePath, base: Self.recordingAudioDirectory(userId: userId))
        var result = item
        if !absolute.isEmpty, FileManager.default.fileExists(atPath: absolute) {
            result = AITranslateRecordItem(
                id: item.id,
                title: item.title,
                date: item.date,
                time: item.time,
                type: item.type,
                isTranscribed: item.isTranscribed,
                audioURL: URL(fileURLWithPath: absolute),
                recognitionSessionId: item.recognitionSessionId,
                deviceUUID: item.deviceUUID,
                fileCluster: item.fileCluster
            )
        }

        lock.lock()
        _items.insert(result, at: 0)
        lock.unlock()
        return result
    }

    // MARK: - 重命名

    @discardableResult
    func renameItem(id: String, newTitle: String) throws -> AITranslateRecordItem {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw AIRecordError.nameEmpty }

        let userId = currentUserId
        var hasConflict = false
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT COUNT(*) FROM \(self.itemTable) WHERE user_id = ? AND title = ? AND id <> ?",
                    values: [userId, title, id]
                )
                if rs.next() {
                    hasConflict = rs.int(forColumnIndex: 0) > 0
                }
                rs.close()
            } catch {
                hasConflict = false
            }
        }
        guard !hasConflict else { throw AIRecordError.nameConflict }

        var updatedItem: AITranslateRecordItem?
        var fileError: Error?

        queue.inTransaction { db, rollback in
            do {
                let rs = try db.executeQuery(
                    "SELECT device_uuid, file_cluster, date, time, type, is_transcribed, audio_path, recognition_session_id FROM \(self.itemTable) WHERE id = ? AND user_id = ?",
                    values: [id, userId]
                )
                guard rs.next() else {
                    rs.close()
                    throw AIRecordError.itemNotFound
                }
                let deviceUUID = rs.string(forColumn: "device_uuid") ?? ""
                let fileCluster = UInt32(rs.longLongInt(forColumn: "file_cluster"))
                let date = rs.string(forColumn: "date") ?? ""
                let time = rs.string(forColumn: "time") ?? ""
                let typeValue = Int(rs.int(forColumn: "type"))
                let isTranscribed = rs.int(forColumn: "is_transcribed") == 1
                let oldStored = rs.string(forColumn: "audio_path") ?? ""
                let recognitionSessionId = rs.string(forColumn: "recognition_session_id") ?? ""
                rs.close()

                let oldAbsolute = Self.absolutePath(forStored: oldStored, base: Self.recordingAudioDirectory(userId: userId))
                var newStored = oldStored
                var newAbsolute = oldAbsolute
                if !oldAbsolute.isEmpty {
                    let fileManager = FileManager.default
                    if fileManager.fileExists(atPath: oldAbsolute) {
                        let ext = (oldAbsolute as NSString).pathExtension
                        let newFileName = "\(title).\(ext)"
                        let candidate = (Self.recordingAudioDirectory(userId: userId) as NSString).appendingPathComponent(newFileName)
                        if candidate != oldAbsolute {
                            try fileManager.moveItem(atPath: oldAbsolute, toPath: candidate)
                        }
                        newStored = newFileName
                        newAbsolute = candidate
                    }
                }

                try db.executeUpdate(
                    "UPDATE \(self.itemTable) SET title = ?, audio_path = ? WHERE id = ? AND user_id = ?",
                    values: [title, newStored, id, userId]
                )

                updatedItem = AITranslateRecordItem(
                    id: id,
                    title: title,
                    date: date,
                    time: time,
                    type: AITranslateRecordType(rawValue: typeValue) ?? .onSite,
                    isTranscribed: isTranscribed,
                    audioURL: newAbsolute.isEmpty ? nil : URL(fileURLWithPath: newAbsolute),
                    recognitionSessionId: recognitionSessionId,
                    deviceUUID: deviceUUID,
                    fileCluster: fileCluster
                )
            } catch {
                fileError = error
                rollback.pointee = true
            }
        }

        if let fileError = fileError { throw fileError }
        guard let result = updatedItem else { throw AIRecordError.itemNotFound }

        lock.lock()
        if let idx = _items.firstIndex(where: { $0.id == id }) {
            _items[idx] = result
        }
        lock.unlock()
        return result
    }

    // MARK: - 标记已转写

    func markTranscribed(id: String, recognitionSessionId: String) throws {
        let userId = currentUserId
        var dbError: Error?

        queue.inTransaction { db, rollback in
            do {
                try db.executeUpdate(
                    "UPDATE \(self.itemTable) SET is_transcribed = 1, recognition_session_id = ? WHERE id = ? AND user_id = ?",
                    values: [recognitionSessionId, id, userId]
                )
            } catch {
                dbError = error
                rollback.pointee = true
            }
        }

        if let dbError = dbError { throw dbError }

        lock.lock()
        if let idx = _items.firstIndex(where: { $0.id == id }) {
            let old = _items[idx]
            _items[idx] = AITranslateRecordItem(
                id: old.id,
                title: old.title,
                date: old.date,
                time: old.time,
                type: old.type,
                isTranscribed: true,
                audioURL: old.audioURL,
                recognitionSessionId: recognitionSessionId,
                deviceUUID: old.deviceUUID,
                fileCluster: old.fileCluster
            )
        }
        lock.unlock()
    }

    // MARK: - 删除录音项

    func deleteItem(id: String) throws {
        try deleteItems([id])
    }

    func deleteItems(_ ids: [String]) throws {
        guard !ids.isEmpty else { return }
        let userId = currentUserId
        var removedItemPaths: [String] = []
        var removedSessionIds: [String] = []
        var removedSessionAudioPaths: [String] = []
        var removedDeviceFiles: [(deviceUUID: String, fileCluster: UInt32)] = []
        var dbError: Error?

        queue.inTransaction { db, rollback in
            do {
                // 1) 收集要删除的录音项及其关联识别会话
                for id in ids {
                    let rs = try db.executeQuery(
                        "SELECT device_uuid, file_cluster, audio_path, recognition_session_id FROM \(self.itemTable) WHERE id = ? AND user_id = ?",
                        values: [id, userId]
                    )
                    if rs.next() {
                        let deviceUUID = rs.string(forColumn: "device_uuid") ?? ""
                        let fileCluster = UInt32(rs.longLongInt(forColumn: "file_cluster"))
                        let stored = rs.string(forColumn: "audio_path") ?? ""
                        let sessionId = rs.string(forColumn: "recognition_session_id") ?? ""
                        if !deviceUUID.isEmpty && fileCluster != 0 {
                            removedDeviceFiles.append((deviceUUID, fileCluster))
                        }
                        if !stored.isEmpty {
                            removedItemPaths.append(Self.absolutePath(forStored: stored, base: Self.recordingAudioDirectory(userId: userId)))
                        }
                        if !sessionId.isEmpty {
                            removedSessionIds.append(sessionId)
                        }
                    }
                    rs.close()
                }

                // 2) 级联删除识别会话 + 分段 + 识别音频
                for sessionId in removedSessionIds {
                    let rs = try db.executeQuery(
                        "SELECT audio_file_path FROM \(self.sessionTable) WHERE session_id = ? AND user_id = ?",
                        values: [sessionId, userId]
                    )
                    if rs.next() {
                        let stored = rs.string(forColumn: "audio_file_path") ?? ""
                        if !stored.isEmpty {
                            removedSessionAudioPaths.append(Self.absolutePath(forStored: stored, base: Self.recognitionAudioDirectory(userId: userId)))
                        }
                    }
                    rs.close()
                    try db.executeUpdate("DELETE FROM \(self.segmentTable) WHERE session_id = ? AND user_id = ?", values: [sessionId, userId])
                    try db.executeUpdate("DELETE FROM \(self.sessionTable) WHERE session_id = ? AND user_id = ?", values: [sessionId, userId])
                }

                // 3) 删除录音项
                for id in ids {
                    try db.executeUpdate(
                        "DELETE FROM \(self.itemTable) WHERE id = ? AND user_id = ?",
                        values: [id, userId]
                    )
                }
            } catch {
                dbError = error
                rollback.pointee = true
            }
        }

        if let dbError = dbError { throw dbError }

        for path in (removedItemPaths + removedSessionAudioPaths) where !path.isEmpty {
            try? FileManager.default.removeItem(atPath: path)
        }

        for deviceFile in removedDeviceFiles {
            DeviceAudioFileDataManager.shared.deleteFilesAndRecord(
                userId: userId,
                deviceUUID: deviceFile.deviceUUID,
                fileCluster: deviceFile.fileCluster
            )
        }

        lock.lock()
        _items.removeAll { ids.contains($0.id) }
        _sessions.removeAll { removedSessionIds.contains($0.id) }
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "[AIRecordData] 删除录音项 \(ids.count) 个，级联删除识别会话 \(removedSessionIds.count) 个")
    }

    // MARK: - 识别会话

    @discardableResult
    func createSession(
        sessionId: String,
        mode: RecognitionMode,
        title: String,
        sourceLang: String,
        targetLang: String,
        audioFilePath: String,
        recordItemId: String = ""
    ) -> RecognitionSession {
        let storedAudioPath = audioFilePath
        let absoluteAudioPath = Self.absolutePath(forStored: storedAudioPath, base: Self.recognitionAudioDirectory(userId: currentUserId))
        let session = RecognitionSession(
            id: sessionId,
            userId: currentUserId,
            mode: mode.storageMode,
            title: title,
            sourceLang: sourceLang,
            targetLang: targetLang,
            audioFilePath: absoluteAudioPath,
            recordItemId: recordItemId
        )

        queue.inDatabase { db in
            let sql = """
                INSERT OR REPLACE INTO \(self.sessionTable)
                (session_id, user_id, mode, title, source_lang, target_lang, audio_file_path, duration_ms, created_at, record_item_id)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """
            do {
                try db.executeUpdate(
                    sql,
                    values: [
                        session.id,
                        session.userId,
                        session.mode,
                        session.title,
                        session.sourceLang,
                        session.targetLang,
                        storedAudioPath,
                        session.durationMs,
                        session.createdAt.timeIntervalSince1970,
                        session.recordItemId
                    ]
                )
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 会话落库失败: \(error.localizedDescription)")
            }
        }

        lock.lock()
        _sessions.insert(session, at: 0)
        lock.unlock()
        return session
    }

    func insertSegments(sessionId: String, segments: [RecognitionSegment]) {
        guard !segments.isEmpty else { return }
        queue.inTransaction { db, _ in
            let sql = """
                INSERT OR REPLACE INTO \(self.segmentTable)
                (segment_id, session_id, user_id, sort_order, start_ms, end_ms, source_text, target_text, speaker, has_translation, target_audio, is_final, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """
            for segment in segments {
                do {
                    try db.executeUpdate(
                        sql,
                        values: [
                            segment.id,
                            segment.sessionId,
                            segment.userId,
                            segment.sortOrder,
                            segment.startMs,
                            segment.endMs,
                            segment.sourceText,
                            segment.targetText,
                            segment.speaker,
                            segment.hasTranslation ? 1 : 0,
                            segment.targetAudio.isEmpty ? NSNull() : segment.targetAudio,
                            segment.isFinal ? 1 : 0,
                            Date().timeIntervalSince1970
                        ]
                    )
                } catch {
                    JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 分段落库失败: \(error.localizedDescription)")
                }
            }
        }

        lock.lock()
        if let idx = _sessions.firstIndex(where: { $0.id == sessionId }) {
            _sessions[idx].segments.append(contentsOf: segments)
            _sessions[idx].segments.sort { $0.sortOrder < $1.sortOrder }
        }
        lock.unlock()
    }

    func updateSessionDuration(sessionId: String, durationMs: Int) {
        queue.inDatabase { db in
            do {
                try db.executeUpdate(
                    "UPDATE \(self.sessionTable) SET duration_ms = ? WHERE session_id = ?",
                    values: [durationMs, sessionId]
                )
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 更新时长失败: \(error.localizedDescription)")
            }
        }
        lock.lock()
        if let idx = _sessions.firstIndex(where: { $0.id == sessionId }) {
            _sessions[idx].durationMs = durationMs
        }
        lock.unlock()
    }

    /// 将本地源文件复制到按用户隔离的沙盒目录，返回落库路径
    func copyAudioFile(from sourceURL: URL, sessionId: String) -> String? {
        let fileManager = FileManager.default
        let documents = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first ?? NSTemporaryDirectory()
        let dir = (documents as NSString).appendingPathComponent("RecognitionAudio/\(currentUserId)")
        do {
            try fileManager.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: nil)
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 创建音频目录失败: \(error.localizedDescription)")
            return nil
        }
        let ext = sourceURL.pathExtension.isEmpty ? "m4a" : sourceURL.pathExtension
        let fileName = "\(sessionId).\(ext)"
        let destPath = (dir as NSString).appendingPathComponent(fileName)
        do {
            if fileManager.fileExists(atPath: destPath) {
                try fileManager.removeItem(atPath: destPath)
            }
            try fileManager.copyItem(at: sourceURL, to: URL(fileURLWithPath: destPath))
            return fileName
        } catch {
            JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 复制音频失败: \(error.localizedDescription)")
            return nil
        }
    }

    func deleteSessions(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        let fileManager = FileManager.default

        lock.lock()
        let deleting = _sessions.filter { ids.contains($0.id) }
        _sessions.removeAll { ids.contains($0.id) }
        lock.unlock()

        queue.inDatabase { db in
            for sid in ids {
                do {
                    try db.executeUpdate("DELETE FROM \(self.segmentTable) WHERE session_id = ?", values: [sid])
                    try db.executeUpdate("DELETE FROM \(self.sessionTable) WHERE session_id = ?", values: [sid])
                } catch {
                    JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 删除会话失败: \(error.localizedDescription)")
                }
            }
        }

        for session in deleting where !session.audioFilePath.isEmpty {
            try? fileManager.removeItem(atPath: session.audioFilePath)
        }
        JLLogManager.logLevel(.DEBUG, content: "[AIRecordData] 删除 \(ids.count) 个会话")
    }

    func session(with id: String) -> RecognitionSession? {
        lock.lock()
        defer { lock.unlock() }
        return _sessions.first { $0.id == id }
    }

    func reloadRecognitionSessions() {
        loadSessions()
    }

    // MARK: - 用户切换

    func reloadForUserChange() {
        lock.lock()
        _items.removeAll()
        _sessions.removeAll()
        lock.unlock()
    }

    // MARK: - Private

    private func loadSessions() {
        let userId = currentUserId
        var sessions: [RecognitionSession] = []
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT session_id, user_id, mode, title, source_lang, target_lang, audio_file_path, duration_ms, created_at, record_item_id FROM \(self.sessionTable) WHERE user_id = ? ORDER BY created_at DESC",
                    values: [userId]
                )
                var sessionRows: [(String, Int64, String, String, String, String, String, Int, Date, String)] = []
                while rs.next() {
                    let sid = rs.string(forColumn: "session_id") ?? ""
                    let uid = rs.longLongInt(forColumn: "user_id")
                    let mode = rs.string(forColumn: "mode") ?? ""
                    let title = rs.string(forColumn: "title") ?? ""
                    let sourceLang = rs.string(forColumn: "source_lang") ?? ""
                    let targetLang = rs.string(forColumn: "target_lang") ?? ""
                    let storedAudioPath = rs.string(forColumn: "audio_file_path") ?? ""
                    let audioPath = Self.absolutePath(forStored: storedAudioPath, base: Self.recognitionAudioDirectory(userId: userId))
                    let duration = Int(rs.int(forColumn: "duration_ms"))
                    let createdAt = Date(timeIntervalSince1970: rs.double(forColumn: "created_at"))
                    let recordItemId = rs.string(forColumn: "record_item_id") ?? ""
                    sessionRows.append((sid, uid, mode, title, sourceLang, targetLang, audioPath, duration, createdAt, recordItemId))
                }
                rs.close()

                for row in sessionRows {
                    var session = RecognitionSession(
                        id: row.0,
                        userId: row.1,
                        mode: row.2,
                        title: row.3,
                        sourceLang: row.4,
                        targetLang: row.5,
                        audioFilePath: row.6,
                        durationMs: row.7,
                        createdAt: row.8,
                        recordItemId: row.9
                    )
                    let segRS = try db.executeQuery(
                        "SELECT segment_id, user_id, sort_order, start_ms, end_ms, source_text, target_text, speaker, has_translation, target_audio, is_final FROM \(self.segmentTable) WHERE session_id = ? AND user_id = ? ORDER BY sort_order ASC",
                        values: [row.0, userId]
                    )
                    while segRS.next() {
                        let segment = RecognitionSegment(
                            id: segRS.string(forColumn: "segment_id") ?? UUID().uuidString,
                            sessionId: row.0,
                            userId: segRS.longLongInt(forColumn: "user_id"),
                            sortOrder: Int(segRS.int(forColumn: "sort_order")),
                            startMs: Int(segRS.int(forColumn: "start_ms")),
                            endMs: Int(segRS.int(forColumn: "end_ms")),
                            sourceText: segRS.string(forColumn: "source_text") ?? "",
                            targetText: segRS.string(forColumn: "target_text") ?? "",
                            speaker: segRS.string(forColumn: "speaker") ?? "",
                            hasTranslation: segRS.int(forColumn: "has_translation") == 1,
                            targetAudio: segRS.data(forColumn: "target_audio") ?? Data(),
                            isFinal: segRS.int(forColumn: "is_final") == 1
                        )
                        session.segments.append(segment)
                    }
                    segRS.close()
                    sessions.append(session)
                }
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[AIRecordData] 加载识别会话失败: \(error.localizedDescription)")
            }
        }

        lock.lock()
        _sessions = sessions
        lock.unlock()
        JLLogManager.logLevel(.DEBUG, content: "[AIRecordData] 加载 \(sessions.count) 个识别会话, user_id=\(userId)")
    }
}
