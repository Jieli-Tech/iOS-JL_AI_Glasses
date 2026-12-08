//
//  UserDatabaseManager.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/30.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import FMDB
import JLLogHelper

/// 用户信息本地持久化管理器
///
/// 单用户单行表，以 user id 为主键。在 getUserInfo 成功后自动写入，
/// UI 层从 DB 读取作为初始展示，再由网络请求刷新。
final class UserDatabaseManager {

    static let shared = UserDatabaseManager()

    private let queue: FMDatabaseQueue
    private let tableName = "user_info"

    private init() {
        let dbPath = UserDatabaseManager.databasePath()
        guard let q = FMDatabaseQueue(path: dbPath) else {
            fatalError("UserDatabaseManager: 无法创建数据库队列")
        }
        self.queue = q
        createTableIfNeeded()
        JLLogManager.logLevel(.DEBUG, content: "UserDatabaseManager 初始化完成: \(dbPath)")
    }

    deinit {
        queue.close()
    }

    // MARK: - 数据库路径

    private static func databasePath() -> String {
        let documents = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first ?? NSTemporaryDirectory()
        return (documents as NSString).appendingPathComponent("jl_user.db")
    }

    // MARK: - 建表

    private func createTableIfNeeded() {
        queue.inDatabase { db in
            let sql = """
                CREATE TABLE IF NOT EXISTS \(self.tableName) (
                    id          INTEGER PRIMARY KEY NOT NULL,
                    username    TEXT,
                    avatar      TEXT,
                    gender      INTEGER,
                    mobile      TEXT,
                    birthday    TEXT,
                    mac         TEXT,
                    wx_app_openid TEXT,
                    updated_at  REAL
                );
            """
            if !db.executeStatements(sql) {
                JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 建表失败: \(db.lastErrorMessage())")
            } else {
                JLLogManager.logLevel(.DEBUG, content: "UserDatabaseManager 表创建成功")
            }
        }
    }

    // MARK: - 增 / 改

    /// 差量合并：默认「本地已有值优先」，网络返回不会覆盖本地已记录的内容
    ///
    /// 服务端部分接口（如 updateUserInfo）会返回滞后或字段不全的数据，
    /// 若直接覆盖会把用户刚编辑的内容冲掉，因此默认只在本地字段为空时才写入。
    /// - Parameter overwriteExisting: true 时按服务端数据强制覆盖，默认 false。
    func merge(_ info: UserInfoVo, overwriteExisting: Bool = false) {
        let now = Date().timeIntervalSince1970

        queue.inDatabase { db in
            if self.rowExists(db: db, id: info.id) {
                let local = self.info(withId: info.id, db: db)
                let candidates = self.nonNullPairs(info)
                let pairs = candidates.filter { self.shouldWrite(key: $0.key, local: local, overwriteExisting: overwriteExisting) }
                guard !pairs.isEmpty else {
                    self.executeUpdate(db: db, sql: "UPDATE \(self.tableName) SET updated_at = ? WHERE id = ?", values: [now, info.id])
                    return
                }
                let setClause = pairs.map { "\($0.key) = ?" }.joined(separator: ", ")
                let sql = "UPDATE \(self.tableName) SET \(setClause), updated_at = ? WHERE id = ?"
                var values: [Any] = pairs.map { $0.value }
                values.append(now)
                values.append(info.id)
                self.executeUpdate(db: db, sql: sql, values: values)
            } else {
                self.insert(db: db, info: info)
            }
        }
    }

    /// 兼容旧调用：同样遵循「本地已有值优先」，不再做 INSERT OR REPLACE 全量覆盖
    ///
    /// 历史实现会用服务端回包整行替换本地数据，导致用户刚编辑的字段被清空。
    /// 现统一走 merge；确需服务端强制覆盖时使用 `merge(_:overwriteExisting:)`。
    public func insertOrUpdate(_ info: UserInfoVo) {
        merge(info)
    }

    /// 在已有队列事务内执行全量插入或替换
    private func insert(db: FMDatabase, info: UserInfoVo) {
        let now = Date().timeIntervalSince1970
        let sql = """
            INSERT OR REPLACE INTO \(self.tableName) (
                id, username, avatar, gender, mobile, birthday,
                mac, wx_app_openid, updated_at
            ) VALUES (?,?,?,?,?,?,?,?,?)
        """
        do {
            try db.executeUpdate(sql, values: [
                info.id,
                info.username ?? NSNull(),
                info.avatar ?? NSNull(),
                info.gender ?? NSNull(),
                info.mobile ?? NSNull(),
                info.birthday ?? NSNull(),
                info.mac ?? NSNull(),
                info.wxAppOpenid ?? NSNull(),
                now
            ])
            JLLogManager.logLevel(.DEBUG, content: "UserDatabaseManager 写入成功: id=\(info.id)")
        } catch {
            JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 写入失败: \(db.lastErrorMessage())")
        }
    }

    // MARK: - 查

    /// 查询当前用户信息
    func query() -> UserInfoVo? {
        return currentUserInfo()
    }

    /// 按当前登录用户查询；未登录时回退到表内第一条
    private func currentUserInfo() -> UserInfoVo? {
        if let userId = DeviceDatabaseManager.shared.currentUserId {
            return info(withId: userId)
        }
        return currentInfo()
    }

    /// 仅查询表内第一条（未登录时的兜底）
    private func currentInfo() -> UserInfoVo? {
        var result: UserInfoVo?
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT id, username, avatar, gender, mobile, birthday, mac, wx_app_openid FROM \(self.tableName) LIMIT 1",
                    values: nil
                )
                if rs.next() {
                    result = UserInfoVo(
                        id: rs.longLongInt(forColumn: "id"),
                        username: rs.stringNull(forColumn: "username"),
                        avatar: rs.stringNull(forColumn: "avatar"),
                        gender: rs.intNull(forColumn: "gender"),
                        mac: rs.stringNull(forColumn: "mac"),
                        mobile: rs.stringNull(forColumn: "mobile"),
                        wxAppOpenid: rs.stringNull(forColumn: "wx_app_openid"),
                        birthday: rs.stringNull(forColumn: "birthday")
                    )
                }
                rs.close()
            } catch {
                JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 查询失败: \(db.lastErrorMessage())")
            }
        }
        return result
    }

    /// 按指定用户 id 队列查询
    private func info(withId id: Int64) -> UserInfoVo? {
        var result: UserInfoVo?
        queue.inDatabase { db in
            result = self.info(withId: id, db: db)
        }
        return result
    }

    private func info(withId id: Int64, db: FMDatabase) -> UserInfoVo? {
        guard let rs = try? db.executeQuery(
            "SELECT id, username, avatar, gender, mobile, birthday, mac, wx_app_openid FROM \(tableName) WHERE id = ? LIMIT 1",
            values: [id]
        ) else { return nil }
        defer { rs.close() }
        guard rs.next() else { return nil }
        return UserInfoVo(
            id: rs.longLongInt(forColumn: "id"),
            username: rs.stringNull(forColumn: "username"),
            avatar: rs.stringNull(forColumn: "avatar"),
            gender: rs.intNull(forColumn: "gender"),
            mac: rs.stringNull(forColumn: "mac"),
            mobile: rs.stringNull(forColumn: "mobile"),
            wxAppOpenid: rs.stringNull(forColumn: "wx_app_openid"),
            birthday: rs.stringNull(forColumn: "birthday")
        )
    }

    // MARK: - 删

    /// 删除当前用户信息（退出登录 / 注销时调用）
    func deleteAll() {
        queue.inDatabase { db in
            do {
                try db.executeUpdate("DELETE FROM \(self.tableName)", values: nil)
                JLLogManager.logLevel(.DEBUG, content: "UserDatabaseManager 已清空用户信息")
            } catch {
                JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 清空失败: \(db.lastErrorMessage())")
            }
        }
        removeAllLocalAvatars()
    }

    /// 删除指定 id 的用户
    func delete(id: Int64) {
        queue.inDatabase { db in
            do {
                try db.executeUpdate(
                    "DELETE FROM \(self.tableName) WHERE id = ?",
                    values: [id]
                )
                JLLogManager.logLevel(.DEBUG, content: "UserDatabaseManager 已删除 id=\(id)")
            } catch {
                JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 删除失败: \(db.lastErrorMessage())")
            }
        }
    }

    // MARK: - 部分字段更新

    /// 更新用户名
    func updateUsername(_ name: String) {
        guard let userId = DeviceDatabaseManager.shared.currentUserId else {
            JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 当前无登录用户，拒绝更新用户名")
            return
        }
        queue.inDatabase { db in
            let sql = "UPDATE \(self.tableName) SET username = ?, updated_at = ? WHERE id = ?"
            self.executeUpdate(db: db, sql: sql, values: [name, Date().timeIntervalSince1970, userId])
        }
    }

    /// 更新性别
    func updateGender(_ gender: Int) {
        guard let userId = DeviceDatabaseManager.shared.currentUserId else {
            JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 当前无登录用户，拒绝更新性别")
            return
        }
        queue.inDatabase { db in
            let sql = "UPDATE \(self.tableName) SET gender = ?, updated_at = ? WHERE id = ?"
            self.executeUpdate(db: db, sql: sql, values: [gender, Date().timeIntervalSince1970, userId])
        }
    }

    /// 更新生日（格式 "yyyy-MM-dd" 或 "yyyy/MM/dd"）
    func updateBirthday(_ birthday: String) {
        guard let userId = DeviceDatabaseManager.shared.currentUserId else {
            JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 当前无登录用户，拒绝更新生日")
            return
        }
        queue.inDatabase { db in
            let sql = "UPDATE \(self.tableName) SET birthday = ?, updated_at = ? WHERE id = ?"
            self.executeUpdate(db: db, sql: sql, values: [birthday, Date().timeIntervalSince1970, userId])
        }
    }

    /// 更新头像 URL
    func updateAvatar(_ avatar: String) {
        guard let userId = DeviceDatabaseManager.shared.currentUserId else {
            JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 当前无登录用户，拒绝更新头像")
            return
        }
        queue.inDatabase { db in
            let sql = "UPDATE \(self.tableName) SET avatar = ?, updated_at = ? WHERE id = ?"
            self.executeUpdate(db: db, sql: sql, values: [avatar, Date().timeIntervalSince1970, userId])
        }
    }

    /// 更新手机号
    func updateMobile(_ mobile: String) {
        guard let userId = DeviceDatabaseManager.shared.currentUserId else {
            JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 当前无登录用户，拒绝更新手机号")
            return
        }
        queue.inDatabase { db in
            let sql = "UPDATE \(self.tableName) SET mobile = ?, updated_at = ? WHERE id = ?"
            self.executeUpdate(db: db, sql: sql, values: [mobile, Date().timeIntervalSince1970, userId])
        }
    }

    // MARK: - 本地头像文件（按用户隔离）

    /// 本地头像存放目录：Documents/UserAvatar
    private var avatarDirectoryURL: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let directory = documents.appendingPathComponent("UserAvatar", isDirectory: true)
        if !FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        return directory
    }

    /// 指定用户的本地头像文件路径
    func localAvatarFileURL(userId: Int64) -> URL {
        return avatarDirectoryURL.appendingPathComponent("avatar_\(userId).jpg")
    }

    /// 保存当前登录用户的本地头像（退出登录后仍保留，注销账号时清除）
    @discardableResult
    func saveLocalAvatar(_ image: UIImage) -> Bool {
        guard let userId = DeviceDatabaseManager.shared.currentUserId else {
            JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 当前无登录用户，拒绝保存头像")
            return false
        }
        guard let data = image.jpegData(compressionQuality: 0.9) else {
            JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 头像转 JPEG 失败")
            return false
        }
        let url = localAvatarFileURL(userId: userId)
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 本地头像保存失败: \(error.localizedDescription)")
            return false
        }
    }

    /// 读取当前登录用户的本地头像
    func localAvatarImage() -> UIImage? {
        guard let userId = DeviceDatabaseManager.shared.currentUserId else { return nil }
        return localAvatarImage(userId: userId)
    }

    /// 读取指定用户的本地头像
    func localAvatarImage(userId: Int64) -> UIImage? {
        let path = localAvatarFileURL(userId: userId).path
        guard FileManager.default.fileExists(atPath: path),
              let image = UIImage(contentsOfFile: path) else { return nil }
        return image
    }

    /// 当前登录用户是否存在本地头像
    var hasLocalAvatar: Bool {
        return localAvatarImage() != nil
    }

    /// 清空所有本地头像（注销账号时调用）
    private func removeAllLocalAvatars() {
        let directory = avatarDirectoryURL
        guard let contents = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for file in contents {
            try? FileManager.default.removeItem(at: file)
        }
    }

    // MARK: - Merge helpers

    /// 判断某字段是否允许写入：本地优先策略下，本地已有值则跳过
    private func shouldWrite(key: String, local: UserInfoVo?, overwriteExisting: Bool) -> Bool {
        if overwriteExisting { return true }
        guard let local = local else { return true }
        switch key {
        case "username":
            return (local.username ?? "").isEmpty
        case "avatar":
            return (local.avatar ?? "").isEmpty
        case "gender":
            return local.gender == nil
        case "mobile":
            return (local.mobile ?? "").isEmpty
        case "birthday":
            return (local.birthday ?? "").isEmpty
        case "mac":
            return (local.mac ?? "").isEmpty
        case "wx_app_openid":
            return (local.wxAppOpenid ?? "").isEmpty
        default:
            return true
        }
    }

    /// 收集 UserInfoVo 中非 nil 字段 → 列名/值键值对
    private func nonNullPairs(_ info: UserInfoVo) -> [(key: String, value: Any)] {
        var pairs: [(key: String, value: Any)] = []
        if let v = info.username  { pairs.append(("username", v)) }
        if let v = info.avatar    { pairs.append(("avatar", v)) }
        if let v = info.gender    { pairs.append(("gender", v)) }
        if let v = info.mobile    { pairs.append(("mobile", v)) }
        if let v = info.birthday  { pairs.append(("birthday", v)) }
        if let v = info.mac       { pairs.append(("mac", v)) }
        if let v = info.wxAppOpenid { pairs.append(("wx_app_openid", v)) }
        return pairs
    }

    /// 检查指定 id 的行是否存在
    private func rowExists(db: FMDatabase, id: Int64) -> Bool {
        guard let rs = try? db.executeQuery("SELECT 1 FROM \(tableName) WHERE id = ? LIMIT 1", values: [id]) else { return false }
        defer { rs.close() }
        return rs.next()
    }

    // MARK: - Private

    private func executeUpdate(db: FMDatabase, sql: String, values: [Any]) {
        do {
            try db.executeUpdate(sql, values: values)
            JLLogManager.logLevel(.DEBUG, content: "UserDatabaseManager 字段更新成功")
        } catch {
            JLLogManager.logLevel(.ERROR, content: "UserDatabaseManager 字段更新失败: \(db.lastErrorMessage())")
        }
    }
}

// MARK: - FMDB NULL-safe helpers

private extension FMResultSet {

    func stringNull(forColumn column: String) -> String? {
        let val = string(forColumn: column)
        return (val == nil || val == "null") ? nil : val
    }

    func intNull(forColumn column: String) -> Int? {
        let obj = object(forColumn: column)
        if obj == nil || obj is NSNull { return nil }
        return Int(int(forColumn: column))
    }
}
