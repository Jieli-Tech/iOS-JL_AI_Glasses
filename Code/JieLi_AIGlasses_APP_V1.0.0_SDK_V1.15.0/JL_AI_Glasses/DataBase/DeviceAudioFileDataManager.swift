//
//  DeviceAudioFileDataManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/27.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import FMDB
import JLLogHelper

/// 设备音频文件缓存记录
struct DeviceAudioFileRecord {
    let id: String
    let userId: Int64
    let deviceUUID: String
    let fileCluster: UInt32
    let fileIndex: UInt16
    let fileName: String
    let fileSize: UInt32
    let localOpusPath: String
    let localPcmPath: String
    let status: Int

    var key: String {
        "\(deviceUUID)-\(fileCluster)"
    }
}

/// 设备端音频文件缓存管理器
final class DeviceAudioFileDataManager {

    static let shared = DeviceAudioFileDataManager()

    private let queue: FMDatabaseQueue
    private let tableName = "ai_device_audio_files"

    private var currentUserId: Int64 {
        DeviceDatabaseManager.shared.currentUserId ?? 0
    }

    private init() {
        let path = DeviceAudioFileDataManager.databasePath()
        guard let q = FMDatabaseQueue(path: path) else {
            fatalError("DeviceAudioFileDataManager: 无法创建数据库队列")
        }
        self.queue = q
        createTableIfNeeded()
    }

    private static func databasePath() -> String {
        let documents = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first ?? NSTemporaryDirectory()
        return (documents as NSString).appendingPathComponent("jl_ai_record.db")
    }

    private func createTableIfNeeded() {
        queue.inDatabase { db in
            let sql = """
                CREATE TABLE IF NOT EXISTS \(self.tableName) (
                    id              TEXT PRIMARY KEY NOT NULL,
                    user_id         INTEGER NOT NULL,
                    device_uuid     TEXT NOT NULL,
                    file_cluster    INTEGER NOT NULL,
                    file_index      INTEGER NOT NULL DEFAULT 0,
                    file_name       TEXT DEFAULT '',
                    file_size       INTEGER NOT NULL DEFAULT 0,
                    local_opus_path TEXT DEFAULT '',
                    local_pcm_path  TEXT DEFAULT '',
                    status          INTEGER NOT NULL DEFAULT 0,
                    created_at      REAL NOT NULL,
                    updated_at      REAL NOT NULL
                );
            """
            let indexSQL = """
                CREATE INDEX IF NOT EXISTS idx_device_audio_user_device
                ON \(self.tableName)(user_id, device_uuid, file_cluster);
            """
            if !db.executeStatements(sql + indexSQL) {
                JLLogManager.logLevel(.ERROR, content: "[DeviceAudioFileData] 建表失败: \(db.lastErrorMessage())")
            }
        }
    }

    // MARK: - Read

    func fetchAll(userId: Int64, deviceUUID: String) -> [DeviceAudioFileRecord] {
        var records: [DeviceAudioFileRecord] = []
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT id, user_id, device_uuid, file_cluster, file_index, file_name, file_size, local_opus_path, local_pcm_path, status FROM \(self.tableName) WHERE user_id = ? AND device_uuid = ?",
                    values: [userId, deviceUUID]
                )
                while rs.next() {
                    if let record = Self.record(from: rs) {
                        records.append(record)
                    }
                }
                rs.close()
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[DeviceAudioFileData] 查询设备音频缓存失败: \(error.localizedDescription)")
            }
        }
        return records
    }

    func fetch(userId: Int64, deviceUUID: String, fileCluster: UInt32) -> DeviceAudioFileRecord? {
        var record: DeviceAudioFileRecord?
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT id, user_id, device_uuid, file_cluster, file_index, file_name, file_size, local_opus_path, local_pcm_path, status FROM \(self.tableName) WHERE user_id = ? AND device_uuid = ? AND file_cluster = ?",
                    values: [userId, deviceUUID, fileCluster]
                )
                if rs.next() {
                    record = Self.record(from: rs)
                }
                rs.close()
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[DeviceAudioFileData] 查询单条设备音频缓存失败: \(error.localizedDescription)")
            }
        }
        return record
    }

    // MARK: - Write

    func saveOrUpdate(
        userId: Int64,
        deviceUUID: String,
        fileCluster: UInt32,
        fileIndex: UInt16,
        fileName: String,
        fileSize: UInt32,
        localOpusPath: String,
        localPcmPath: String,
        status: Int
    ) {
        let now = Date().timeIntervalSince1970
        let id = "\(deviceUUID)-\(fileCluster)"
        queue.inDatabase { db in
            do {
                try db.executeUpdate(
                    "INSERT OR REPLACE INTO \(self.tableName) (id, user_id, device_uuid, file_cluster, file_index, file_name, file_size, local_opus_path, local_pcm_path, status, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
                    values: [
                        id,
                        userId,
                        deviceUUID,
                        fileCluster,
                        fileIndex,
                        fileName,
                        fileSize,
                        localOpusPath,
                        localPcmPath,
                        status,
                        now,
                        now
                    ]
                )
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[DeviceAudioFileData] 保存设备音频缓存失败: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Delete

    /// 删除缓存记录，并清理对应本地 opus / pcm 文件
    func deleteFilesAndRecord(userId: Int64, deviceUUID: String, fileCluster: UInt32) {
        let record = fetch(userId: userId, deviceUUID: deviceUUID, fileCluster: fileCluster)
        let directory = Self.deviceAudioDirectory(userId: userId, deviceUUID: deviceUUID)

        if let record = record {
            if !record.localOpusPath.isEmpty {
                try? FileManager.default.removeItem(at: directory.appendingPathComponent(record.localOpusPath))
            }
            if !record.localPcmPath.isEmpty {
                try? FileManager.default.removeItem(at: directory.appendingPathComponent(record.localPcmPath))
            }
        }

        queue.inDatabase { db in
            do {
                try db.executeUpdate(
                    "DELETE FROM \(self.tableName) WHERE user_id = ? AND device_uuid = ? AND file_cluster = ?",
                    values: [userId, deviceUUID, fileCluster]
                )
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[DeviceAudioFileData] 删除设备音频缓存失败: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Mapping

    private static func deviceAudioDirectory(userId: Int64, deviceUUID: String) -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return documents.appendingPathComponent("RecordingAudio/\(userId)/DeviceAudio/\(deviceUUID)", isDirectory: true)
    }

    private static func record(from rs: FMResultSet) -> DeviceAudioFileRecord? {
        guard let deviceUUID = rs.string(forColumn: "device_uuid") else { return nil }
        return DeviceAudioFileRecord(
            id: rs.string(forColumn: "id") ?? "",
            userId: rs.longLongInt(forColumn: "user_id"),
            deviceUUID: deviceUUID,
            fileCluster: UInt32(rs.longLongInt(forColumn: "file_cluster")),
            fileIndex: UInt16(rs.int(forColumn: "file_index")),
            fileName: rs.string(forColumn: "file_name") ?? "",
            fileSize: UInt32(rs.longLongInt(forColumn: "file_size")),
            localOpusPath: rs.string(forColumn: "local_opus_path") ?? "",
            localPcmPath: rs.string(forColumn: "local_pcm_path") ?? "",
            status: Int(rs.int(forColumn: "status"))
        )
    }
}
