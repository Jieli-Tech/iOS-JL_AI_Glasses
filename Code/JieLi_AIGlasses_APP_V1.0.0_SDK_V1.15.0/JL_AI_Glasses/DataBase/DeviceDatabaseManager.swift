//
//  DeviceDatabaseManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/18.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import FMDB
import JL_BLEKit
import JLLogHelper

/// 设备持久化管理器（按用户隔离）
///
/// 每个设备记录关联一个 user_id，不同用户登录后只看到自己的设备历史。
/// currentUserId 由 TokenManager 在登录/登出时自动设置。
class DeviceDatabaseManager {

    static let shared = DeviceDatabaseManager()
    static let currentUserDidChange = Notification.Name("com.jieli.db.currentUserDidChange")

    private let queue: FMDatabaseQueue
    private let tableName = "devices"

    // MARK: - 当前用户

    private enum UserKey {
        static let currentUserId = "com.jieli.db.currentUserId"
    }

    /// 当前登录用户 ID（nil = 未登录）
    var currentUserId: Int64? {
        get {
            let raw = UserDefaults.standard.object(forKey: UserKey.currentUserId)
            if let num = raw as? Int64 { return num }
            if let num = raw as? Int { return Int64(num) }
            return nil
        }
        set {
            let previousUserId = currentUserId
            if let id = newValue {
                UserDefaults.standard.set(id, forKey: UserKey.currentUserId)
            } else {
                UserDefaults.standard.removeObject(forKey: UserKey.currentUserId)
            }
            UserDefaults.standard.synchronize()
            JLLogManager.logLevel(.DEBUG, content: "DeviceDatabaseManager currentUserId = \(newValue.map(String.init) ?? "nil")")
            if previousUserId != newValue {
                NotificationCenter.default.post(
                    name: DeviceDatabaseManager.currentUserDidChange,
                    object: newValue
                )
            }
        }
    }

    // MARK: - Init

    private init() {
        let dbPath = DeviceDatabaseManager.databasePath()
        guard let q = FMDatabaseQueue(path: dbPath) else {
            fatalError("DeviceDatabaseManager: 无法创建数据库队列")
        }
        self.queue = q
        createTableIfNeeded()
        JLLogManager.logLevel(.DEBUG, content: "DeviceDatabaseManager 初始化完成: \(dbPath), userId=\(currentUserId.map(String.init) ?? "nil")")
    }

    deinit {
        queue.close()
    }

    // MARK: - 数据库路径

    private static func databasePath() -> String {
        let documents = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first!
        return (documents as NSString).appendingPathComponent("jl_devices.db")
    }

    // MARK: - 建表

    private func createTableIfNeeded() {
        queue.inDatabase { db in
            let sql = """
                CREATE TABLE IF NOT EXISTS \(self.tableName) (
                    uuid        TEXT NOT NULL,
                    name        TEXT,
                    device_type INTEGER,
                    uid         TEXT,
                    pid         TEXT,
                    edr_addr    TEXT,
                    ble_addr    TEXT,
                    serialized_data TEXT,
                    user_id     INTEGER DEFAULT 0,
                    created_at  REAL,
                    updated_at  REAL,
                    PRIMARY KEY (uuid, user_id)
                );
            """
            if !db.executeStatements(sql) {
                JLLogManager.logLevel(.ERROR, content: "建表失败: \(db.lastErrorMessage())")
            } else {
                JLLogManager.logLevel(.DEBUG, content: "数据库表创建成功")
            }
        }
    }

    // MARK: - 序列化

    /// 将 JL_EntityM 序列化为 JSON 字符串
    private func serialize(_ entity: JL_EntityM) -> String? {
        let dict: [String: Any] = [
            "uuid": entity.mUUID,
            "name": entity.mItem,
            "device_type": entity.mType.rawValue,
            "uid": entity.mUID,
            "pid": entity.mPID,
            "edr_addr": entity.mEdr,
            "ble_addr": entity.mBleAddr,
        ]
        guard let jsonData = try? JSONSerialization.data(withJSONObject: dict, options: []) else {
            JLLogManager.logLevel(.ERROR, content: "序列化设备失败: \(entity.mUUID)")
            return nil
        }
        let jsonString = String(data: jsonData, encoding: .utf8)
        JLLogManager.logLevel(.DEBUG, content: "序列化设备: \(entity.mPeripheral?.name ?? entity.mUUID), 数据: \(jsonString ?? "nil")")
        return jsonString
    }

    /// 从 JSON 字符串反序列化到 JL_EntityM（不含 CBPeripheral）
    private func deserialize(_ jsonString: String) -> JL_EntityM? {
        guard let jsonData = jsonString.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            JLLogManager.logLevel(.ERROR, content: "反序列化设备失败: JSON 解析错误")
            return nil
        }
        let entity = JL_EntityM()
        entity.setBleItem(dict["name"] as? String ?? "")
        entity.mUUID = dict["uuid"] as? String ?? ""
        entity.mType = JL_DeviceType(rawValue: dict["device_type"] as? Int ?? 0) ?? JL_DeviceType(rawValue: 0)!
        entity.mUID = dict["uid"] as? String ?? ""
        entity.mPID = dict["pid"] as? String ?? ""
        entity.mEdr = dict["edr_addr"] as? String ?? ""
        entity.mBleAddr = dict["ble_addr"] as? String ?? ""
        JLLogManager.logLevel(.DEBUG, content: "反序列化设备: \(entity.mUUID), 名称: \(dict["name"] as? String ?? "")")
        return entity
    }

    // MARK: - 增 / 改

    /// 插入或更新设备信息（以 uuid + user_id 唯一）
    func insertOrUpdate(_ entity: JL_EntityM) {
        let uuid = entity.mUUID
        guard !uuid.isEmpty else {
            JLLogManager.logLevel(.ERROR, content: "insertOrUpdate 失败: uuid 为空")
            return
        }
        let userId = currentUserId ?? 0
        let now = Date().timeIntervalSince1970
        let name = entity.mPeripheral?.name ?? entity.mItem
        let serialized = serialize(entity) ?? ""

        JLLogManager.logLevel(.DEBUG, content: "准备保存设备: \(name)(\(uuid)), user_id=\(userId)")

        queue.inDatabase { db in
            let existing = try? db.executeQuery(
                "SELECT uuid FROM \(self.tableName) WHERE uuid = ? AND user_id = ?",
                values: [uuid, userId]
            )
            let isExisting = existing?.next() == true
            existing?.close()

            if isExisting {
                let sql = """
                    UPDATE \(self.tableName) SET
                        name=?, device_type=?, uid=?, pid=?,
                        edr_addr=?, ble_addr=?,
                        serialized_data=?, updated_at=?
                    WHERE uuid=? AND user_id=?
                """
                do {
                    try db.executeUpdate(sql, values: [
                        name, Int(entity.mType.rawValue),
                        entity.mUID, entity.mPID,
                        entity.mEdr, entity.mBleAddr,
                        serialized, now, uuid, userId
                    ])
                    JLLogManager.logLevel(.DEBUG, content: "设备已更新: \(name)(\(uuid)), user_id=\(userId)")
                } catch {
                    JLLogManager.logLevel(.ERROR, content: "更新设备失败: \(name)(\(uuid)), 错误: \(db.lastErrorMessage())")
                }
            } else {
                let sql = """
                    INSERT INTO \(self.tableName) (
                        uuid, name, device_type, uid, pid,
                        edr_addr, ble_addr,
                        serialized_data, user_id, created_at, updated_at
                    ) VALUES (?,?,?,?,?,?,?,?,?,?,?)
                """
                do {
                    try db.executeUpdate(sql, values: [
                        uuid, name, Int(entity.mType.rawValue),
                        entity.mUID, entity.mPID,
                        entity.mEdr, entity.mBleAddr,
                        serialized, userId, now, now
                    ])
                    JLLogManager.logLevel(.DEBUG, content: "设备已插入: \(name)(\(uuid)), user_id=\(userId)")
                } catch {
                    JLLogManager.logLevel(.ERROR, content: "插入设备失败: \(name)(\(uuid)), 错误: \(db.lastErrorMessage())")
                }
            }
        }
    }

    // MARK: - 删

    /// 删除当前用户的指定设备
    func delete(uuid: String) {
        let userId = currentUserId ?? 0
        JLLogManager.logLevel(.DEBUG, content: "准备删除设备: \(uuid), user_id=\(userId)")
        queue.inDatabase { db in
            do {
                try db.executeUpdate(
                    "DELETE FROM \(self.tableName) WHERE uuid = ? AND user_id = ?",
                    values: [uuid, userId]
                )
                JLLogManager.logLevel(.DEBUG, content: "设备已删除: \(uuid), user_id=\(userId)")
            } catch {
                JLLogManager.logLevel(.ERROR, content: "删除设备失败: \(uuid), 错误: \(db.lastErrorMessage())")
            }
        }
    }

    /// 删除当前用户的所有设备
    func deleteAll() {
        let userId = currentUserId ?? 0
        JLLogManager.logLevel(.DEBUG, content: "准备清空当前用户设备, user_id=\(userId)")
        queue.inDatabase { db in
            do {
                try db.executeUpdate("DELETE FROM \(self.tableName) WHERE user_id = ?", values: [userId])
                JLLogManager.logLevel(.DEBUG, content: "当前用户设备已清空, user_id=\(userId)")
            } catch {
                JLLogManager.logLevel(.ERROR, content: "清空设备失败, 错误: \(db.lastErrorMessage())")
            }
        }
    }

    /// 按名称删除当前用户的设备
    func deleteByName(_ name: String) {
        let userId = currentUserId ?? 0
        JLLogManager.logLevel(.DEBUG, content: "按名称删除设备: \(name), user_id=\(userId)")
        queue.inDatabase { db in
            do {
                try db.executeUpdate(
                    "DELETE FROM \(self.tableName) WHERE name = ? AND user_id = ?",
                    values: [name, userId]
                )
                JLLogManager.logLevel(.DEBUG, content: "设备已删除(name): \(name)")
            } catch {
                JLLogManager.logLevel(.ERROR, content: "按名称删除失败: \(db.lastErrorMessage())")
            }
        }
    }

    // MARK: - 查

    /// 查询当前用户的单个设备
    func query(uuid: String) -> JL_EntityM? {
        let userId = currentUserId ?? 0
        var result: JL_EntityM?
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT serialized_data FROM \(self.tableName) WHERE uuid = ? AND user_id = ?",
                    values: [uuid, userId]
                )
                if rs.next(), let json = rs.string(forColumn: "serialized_data") {
                    result = self.deserialize(json)
                }
                rs.close()
            } catch {
                JLLogManager.logLevel(.ERROR, content: "查询设备失败: \(uuid), 错误: \(db.lastErrorMessage())")
            }
        }
        return result
    }

    /// 查询当前用户的所有设备（按更新日期倒序）
    func queryAll() -> [JL_EntityM] {
        let userId = currentUserId ?? 0
        JLLogManager.logLevel(.DEBUG, content: "查询当前用户设备, user_id=\(userId)")
        var results: [JL_EntityM] = []
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT serialized_data FROM \(self.tableName) WHERE user_id = ? ORDER BY updated_at DESC",
                    values: [userId]
                )
                while rs.next() {
                    if let json = rs.string(forColumn: "serialized_data"),
                       let entity = self.deserialize(json) {
                        results.append(entity)
                    }
                }
                rs.close()
                JLLogManager.logLevel(.DEBUG, content: "查询到 \(results.count) 个设备, user_id=\(userId)")
            } catch {
                JLLogManager.logLevel(.ERROR, content: "查询所有设备失败, 错误: \(db.lastErrorMessage())")
            }
        }
        return results
    }

    /// 模糊搜索当前用户的设备名
    func search(name: String) -> [JL_EntityM] {
        let userId = currentUserId ?? 0
        var results: [JL_EntityM] = []
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT serialized_data FROM \(self.tableName) WHERE name LIKE ? AND user_id = ? ORDER BY updated_at DESC",
                    values: ["%\(name)%", userId]
                )
                while rs.next() {
                    if let json = rs.string(forColumn: "serialized_data"),
                       let entity = self.deserialize(json) {
                        results.append(entity)
                    }
                }
                rs.close()
            } catch {
                JLLogManager.logLevel(.ERROR, content: "搜索设备失败: \(name), 错误: \(db.lastErrorMessage())")
            }
        }
        return results
    }

    /// 当前用户的设备数量
    func count() -> Int {
        let userId = currentUserId ?? 0
        var result = 0
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT COUNT(*) as cnt FROM \(self.tableName) WHERE user_id = ?",
                    values: [userId]
                )
                if rs.next() {
                    result = Int(rs.int(forColumn: "cnt"))
                }
                rs.close()
            } catch {
                JLLogManager.logLevel(.ERROR, content: "查询设备数量失败, 错误: \(db.lastErrorMessage())")
            }
        }
        return result
    }

    /// 判断当前用户下设备是否存在
    func exists(uuid: String) -> Bool {
        let userId = currentUserId ?? 0
        var result = false
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT 1 FROM \(self.tableName) WHERE uuid = ? AND user_id = ? LIMIT 1",
                    values: [uuid, userId]
                )
                result = rs.next()
                rs.close()
            } catch {
                JLLogManager.logLevel(.ERROR, content: "检查设备存在性失败: \(uuid), 错误: \(db.lastErrorMessage())")
            }
        }
        return result
    }

    // MARK: - 批量操作

    /// 批量插入或更新（当前用户）
    func insertOrUpdateBatch(_ entities: [JL_EntityM]) {
        JLLogManager.logLevel(.DEBUG, content: "批量插入/更新 \(entities.count) 个设备")
        guard !entities.isEmpty else { return }

        let userId = currentUserId ?? 0
        var successCount = 0
        var failCount = 0

        queue.inTransaction { db, rollback in
            for entity in entities {
                let uuid = entity.mUUID
                guard !uuid.isEmpty else { failCount += 1; continue }
                let now = Date().timeIntervalSince1970
                let name = entity.mPeripheral?.name ?? entity.mItem
                let serialized = self.serialize(entity) ?? ""

                let sql = """
                    INSERT OR REPLACE INTO \(self.tableName) (
                        uuid, name, device_type, uid, pid,
                        edr_addr, ble_addr,
                        serialized_data, user_id, created_at, updated_at
                    ) VALUES (?,?,?,?,?,?,?,?,?,
                        COALESCE((SELECT created_at FROM \(self.tableName) WHERE uuid=? AND user_id=?), ?),
                        ?)
                """
                do {
                    try db.executeUpdate(sql, values: [
                        uuid, name, Int(entity.mType.rawValue),
                        entity.mUID, entity.mPID,
                        entity.mEdr, entity.mBleAddr,
                        serialized, userId,
                        uuid, userId, now, now
                    ])
                    successCount += 1
                } catch {
                    failCount += 1
                    JLLogManager.logLevel(.ERROR, content: "批量操作失败: \(name)(\(uuid)), 错误: \(db.lastErrorMessage())")
                }
            }
        }
        JLLogManager.logLevel(.DEBUG, content: "批量操作完成: 成功 \(successCount), 失败 \(failCount)")
    }
}
