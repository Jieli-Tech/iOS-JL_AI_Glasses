
//
//  TranslationRecordManager.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/29.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import FMDB

/// 翻译记录数据库管理器
///
/// 基于 FMDB + FMDatabaseQueue 的线程安全单例。
/// 表结构采用「固定核心字段 + JSON extras 扩展字段」模式，
/// 新增参数只需在 TranslationExtras 中添加可选属性，无需改表。
class TranslationRecordManager {

    // MARK: - Singleton

    static let shared = TranslationRecordManager()

    private let queue: FMDatabaseQueue
    private let tableName = "translation_records"

    private init() {
        let dbPath = TranslationRecordManager.databasePath()
        guard let q = FMDatabaseQueue(path: dbPath) else {
            fatalError("TranslationRecordManager: 无法创建数据库队列")
        }
        self.queue = q
        createTableIfNeeded()
    }

    deinit {
        queue.close()
    }

    // MARK: - 数据库路径

    /// 使用 Documents 目录下的独立数据库文件
    private static func databasePath() -> String {
        let documents = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first!
        return (documents as NSString).appendingPathComponent("translation_records.db")
    }

    // MARK: - 建表

    /// 核心字段为独立列，扩展参数归入 `extras` JSON 列
    private func createTableIfNeeded() {
        queue.inDatabase { db in
            let sql = """
                CREATE TABLE IF NOT EXISTS \(self.tableName) (
                    id           INTEGER PRIMARY KEY AUTOINCREMENT,
                    source_text  TEXT    NOT NULL DEFAULT '',
                    target_text  TEXT    NOT NULL DEFAULT '',
                    created_at   REAL    NOT NULL,
                    extras       TEXT    NOT NULL DEFAULT '{}'
                );
            """
            guard db.executeStatements(sql) else {
                print("[TranslationRecordManager] 建表失败: \(db.lastErrorMessage())")
                return
            }

            // 索引
            let indexes = [
                "CREATE INDEX IF NOT EXISTS idx_records_created_at ON \(self.tableName)(created_at DESC);",
                "CREATE INDEX IF NOT EXISTS idx_records_source ON \(self.tableName)(source_text);",
                "CREATE INDEX IF NOT EXISTS idx_records_target ON \(self.tableName)(target_text);",
            ]
            for idxSQL in indexes {
                if !db.executeStatements(idxSQL) {
                    print("[TranslationRecordManager] 创建索引失败: \(db.lastErrorMessage())")
                }
            }
        }
    }

    // MARK: - 序列化 / 反序列化

    /// 将 TranslationExtras 序列化为 JSON 字符串
    private func serializeExtras(_ extras: TranslationExtras) -> String {
        guard let data = try? JSONEncoder().encode(extras),
              let json = String(data: data, encoding: .utf8)
        else {
            return "{}"
        }
        return json
    }

    /// 将 JSON 字符串反序列化为 TranslationExtras
    private func deserializeExtras(_ json: String) -> TranslationExtras {
        guard let data = json.data(using: .utf8),
              let extras = try? JSONDecoder().decode(TranslationExtras.self, from: data)
        else {
            return TranslationExtras()
        }
        return extras
    }

    // MARK: - 增

    /// 插入一条翻译记录
    /// - Parameters:
    ///   - sourceText: 原文
    ///   - targetText: 译文
    ///   - extras: 扩展参数（语言方向、翻译模式等）
    /// - Returns: 插入成功后的记录 ID，失败返回 nil
    @discardableResult
    func insert(sourceText: String, targetText: String, extras: TranslationExtras) -> Int64? {
        guard !sourceText.isEmpty, !targetText.isEmpty else {
            print("[TranslationRecordManager] 跳过空文本插入")
            return nil
        }

        let now = Date().timeIntervalSince1970
        let extrasJSON = serializeExtras(extras)
        var insertedId: Int64?

        queue.inDatabase { db in
            let sql = """
                INSERT INTO \(self.tableName) (source_text, target_text, created_at, extras)
                VALUES (?, ?, ?, ?)
            """
            do {
                try db.executeUpdate(sql, values: [sourceText, targetText, now, extrasJSON])
                insertedId = db.lastInsertRowId
            } catch {
                print("[TranslationRecordManager] 插入失败: \(db.lastErrorMessage())")
            }
        }
        return insertedId
    }

    // MARK: - 查

    /// 查询所有记录（按时间倒序）
    func queryAll() -> [TranslationRecord] {
        var results: [TranslationRecord] = []
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT id, source_text, target_text, created_at, extras FROM \(self.tableName) ORDER BY created_at DESC",
                    values: nil
                )
                while rs.next() {
                    if let record = self.record(from: rs) {
                        results.append(record)
                    }
                }
                rs.close()
            } catch {
                print("[TranslationRecordManager] 查询所有记录失败: \(db.lastErrorMessage())")
            }
        }
        return results
    }

    /// 分页查询
    /// - Parameters:
    ///   - page: 页码（从 0 开始）
    ///   - pageSize: 每页条数
    func query(page: Int, pageSize: Int = 50) -> [TranslationRecord] {
        var results: [TranslationRecord] = []
        let offset = page * pageSize
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT id, source_text, target_text, created_at, extras FROM \(self.tableName) ORDER BY created_at DESC LIMIT ? OFFSET ?",
                    values: [pageSize, offset]
                )
                while rs.next() {
                    if let record = self.record(from: rs) {
                        results.append(record)
                    }
                }
                rs.close()
            } catch {
                print("[TranslationRecordManager] 分页查询失败: \(db.lastErrorMessage())")
            }
        }
        return results
    }

    /// 模糊搜索（原文 / 译文）
    func search(keyword: String) -> [TranslationRecord] {
        guard !keyword.isEmpty else { return queryAll() }
        var results: [TranslationRecord] = []
        let pattern = "%\(keyword)%"
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT id, source_text, target_text, created_at, extras FROM \(self.tableName) WHERE source_text LIKE ? OR target_text LIKE ? ORDER BY created_at DESC",
                    values: [pattern, pattern]
                )
                while rs.next() {
                    if let record = self.record(from: rs) {
                        results.append(record)
                    }
                }
                rs.close()
            } catch {
                print("[TranslationRecordManager] 搜索失败: \(db.lastErrorMessage())")
            }
        }
        return results
    }

    // MARK: - 删

    /// 批量删除指定 ID 的记录
    func delete(ids: [Int64]) {
        guard !ids.isEmpty else { return }

        // Query audio file paths before deletion
        var audioPaths: [String] = []
        queue.inDatabase { db in
            let placeholders = ids.map { _ in "?" }.joined(separator: ",")
            let sql = "SELECT extras FROM \(self.tableName) WHERE id IN (\(placeholders))"
            if let rs = try? db.executeQuery(sql, values: ids) {
                while rs.next() {
                    let json = rs.string(forColumn: "extras") ?? "{}"
                    let extras = self.deserializeExtras(json)
                    if let path = extras.audioFilePath, !path.isEmpty {
                        audioPaths.append(path)
                    }
                }
                rs.close()
            }
        }

        // Delete audio files
        for path in audioPaths {
            SimulAudioStore.delete(filePath: path)
        }

        // Delete DB records
        queue.inDatabase { db in
            let placeholders = ids.map { _ in "?" }.joined(separator: ",")
            let sql = "DELETE FROM \(self.tableName) WHERE id IN (\(placeholders))"
            do {
                try db.executeUpdate(sql, values: ids.map { $0 as AnyObject })
                print("[TranslationRecordManager] 批量删除 \(ids.count) 条记录, 清理 \(audioPaths.count) 个音频文件")
            } catch {
                print("[TranslationRecordManager] 批量删除失败: \(db.lastErrorMessage())")
            }
        }
    }

    /// 清空所有记录
    func deleteAll() {
        queue.inDatabase { db in
            do {
                try db.executeUpdate("DELETE FROM \(self.tableName)", values: nil)
                print("[TranslationRecordManager] 已清空所有记录")
            } catch {
                print("[TranslationRecordManager] 清空失败: \(db.lastErrorMessage())")
            }
        }
    }

    // MARK: - 计数

    /// 总记录数
    func count() -> Int {
        var result = 0
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery("SELECT COUNT(*) as cnt FROM \(self.tableName)", values: nil)
                if rs.next() {
                    result = Int(rs.int(forColumn: "cnt"))
                }
                rs.close()
            } catch {
                print("[TranslationRecordManager] 计数失败: \(db.lastErrorMessage())")
            }
        }
        return result
    }

    // MARK: - Helpers

    /// 将 FMDB ResultSet 的一行映射为 TranslationRecord
    private func record(from rs: FMResultSet) -> TranslationRecord? {
        let extrasJSON = rs.string(forColumn: "extras") ?? "{}"
        let extras = deserializeExtras(extrasJSON)
        return TranslationRecord(
            id: Int64(rs.longLongInt(forColumn: "id")),
            sourceText: rs.string(forColumn: "source_text") ?? "",
            targetText: rs.string(forColumn: "target_text") ?? "",
            createdAt: rs.double(forColumn: "created_at"),
            extras: extras
        )
    }
}

// MARK: - 通知名称

extension Notification.Name {
    /// 翻译记录保存完成通知 — HistoryViewModel 监听此通知刷新列表
    static let translationRecordDidSave = Notification.Name("translationRecordDidSave")
}
