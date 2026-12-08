//
//  ScheduleViewModel.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/1.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import EventKit
import FMDB
import UIKit
import RxSwift
import RxCocoa
import RswiftResources
import JLLogHelper

// MARK: - 日程数据库

/// 日程提醒持久化管理器，按当前登录用户隔离
final class ScheduleDatabaseManager {

    static let shared = ScheduleDatabaseManager()

    private let queue: FMDatabaseQueue
    private let tableName = "schedule_items"

    private var currentUserId: Int64 {
        DeviceDatabaseManager.shared.currentUserId ?? 0
    }

    private init() {
        let documents = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first
            ?? NSTemporaryDirectory()
        let dbPath = (documents as NSString).appendingPathComponent("jl_schedule.db")
        guard let q = FMDatabaseQueue(path: dbPath) else {
            fatalError("ScheduleDatabaseManager: 无法创建数据库队列")
        }
        self.queue = q
        createTableIfNeeded()
    }

    private func createTableIfNeeded() {
        queue.inDatabase { db in
            let sql = """
                CREATE TABLE IF NOT EXISTS \(self.tableName) (
                    id TEXT NOT NULL,
                    user_id INTEGER NOT NULL DEFAULT 0,
                    title TEXT,
                    timestamp REAL,
                    repeat_rule INTEGER,
                    system_reminder_id TEXT,
                    created_at REAL,
                    updated_at REAL,
                    PRIMARY KEY (id, user_id)
                );
            """
            if !db.executeStatements(sql) {
                JLLogManager.logLevel(.ERROR, content: "[ScheduleDB] 建表失败: \(db.lastErrorMessage())")
            }
        }
    }

    func insert(_ item: ScheduleItem) {
        let now = Date().timeIntervalSince1970
        queue.inDatabase { db in
            let sql = """
                INSERT OR REPLACE INTO \(self.tableName) (
                    id, user_id, title, timestamp, repeat_rule,
                    system_reminder_id, created_at, updated_at
                ) VALUES (?,?,?,?,?,?,?,?)
            """
            do {
                try db.executeUpdate(sql, values: [
                    item.id,
                    self.currentUserId,
                    item.title,
                    item.timestamp.timeIntervalSince1970,
                    item.repeatRule.rawValue,
                    item.systemReminderIdentifier ?? NSNull(),
                    now,
                    now
                ])
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[ScheduleDB] 插入失败: \(db.lastErrorMessage())")
            }
        }
    }

    func fetchAll() -> [ScheduleItem] {
        var items: [ScheduleItem] = []
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT * FROM \(self.tableName) WHERE user_id = ? ORDER BY timestamp DESC",
                    values: [self.currentUserId]
                )
                while rs.next() {
                    items.append(self.mapItem(rs))
                }
                rs.close()
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[ScheduleDB] 查询失败: \(db.lastErrorMessage())")
            }
        }
        return items
    }

    func delete(id: String) {
        queue.inDatabase { db in
            try? db.executeUpdate(
                "DELETE FROM \(self.tableName) WHERE id = ? AND user_id = ?",
                values: [id, self.currentUserId]
            )
        }
    }

    func deleteMatching(keyword: String) -> Int {
        var count = 0
        queue.inDatabase { db in
            do {
                let rs = try db.executeQuery(
                    "SELECT id FROM \(self.tableName) WHERE user_id = ? AND title LIKE ?",
                    values: [self.currentUserId, "%\(keyword)%"]
                )
                var ids: [String] = []
                while rs.next() {
                    if let id = rs.string(forColumn: "id") {
                        ids.append(id)
                    }
                }
                rs.close()
                for id in ids {
                    try? db.executeUpdate(
                        "DELETE FROM \(self.tableName) WHERE id = ? AND user_id = ?",
                        values: [id, self.currentUserId]
                    )
                    count += 1
                }
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[ScheduleDB] 按关键字删除失败: \(db.lastErrorMessage())")
            }
        }
        return count
    }

    func setSystemReminderIdentifier(itemId: String, identifier: String?) {
        queue.inDatabase { db in
            do {
                try db.executeUpdate(
                    "UPDATE \(self.tableName) SET system_reminder_id = ?, updated_at = ? WHERE id = ? AND user_id = ?",
                    values: [identifier ?? NSNull(), Date().timeIntervalSince1970, itemId, self.currentUserId]
                )
            } catch {
                JLLogManager.logLevel(.ERROR, content: "[ScheduleDB] 更新系统提醒标识失败: \(db.lastErrorMessage())")
            }
        }
    }

    private func mapItem(_ rs: FMResultSet) -> ScheduleItem {
        ScheduleItem(
            id: rs.string(forColumn: "id") ?? UUID().uuidString,
            title: rs.string(forColumn: "title") ?? "",
            timestamp: Date(timeIntervalSince1970: rs.double(forColumn: "timestamp")),
            repeatRule: ScheduleRepeat(rawValue: Int(rs.int(forColumn: "repeat_rule"))) ?? .none,
            systemReminderIdentifier: rs.string(forColumn: "system_reminder_id")
        )
    }
}

// MARK: - 系统提醒同步

final class SystemReminderSyncer {

    static let shared = SystemReminderSyncer()

    private let store = EKEventStore()

    func sync(item: ScheduleItem, completion: @escaping (Result<String, Error>) -> Void) {
        PermissionManager.shared.require([.reminders], onDenied: {
            completion(.failure(ScheduleSyncError.permissionDenied))
        }, onGranted: { [weak self] in
            guard let self = self else { return }
            self.createReminder(item: item, completion: completion)
        })
    }

    private func createReminder(item: ScheduleItem, completion: @escaping (Result<String, Error>) -> Void) {
        guard let calendar = store.defaultCalendarForNewReminders() else {
            completion(.failure(ScheduleSyncError.noDefaultCalendar))
            return
        }
        let reminder = EKReminder(eventStore: store)
        reminder.title = item.title
        reminder.calendar = calendar
        reminder.dueDateComponents = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: item.timestamp
        )
        reminder.addAlarm(EKAlarm(absoluteDate: item.timestamp))
        if let rule = Self.recurrenceRule(for: item.repeatRule) {
            reminder.recurrenceRules = [rule]
        }
        do {
            try store.save(reminder, commit: true)
            completion(.success(reminder.calendarItemIdentifier))
        } catch {
            completion(.failure(error))
        }
    }

    private static func recurrenceRule(for repeatRule: ScheduleRepeat) -> EKRecurrenceRule? {
        switch repeatRule {
        case .none, .hourly:
            return nil
        case .daily:
            return EKRecurrenceRule(recurrenceWith: .daily, interval: 1, end: nil)
        case .weekly:
            return EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, end: nil)
        case .monthly:
            return EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil)
        }
    }
}

private enum ScheduleSyncError: LocalizedError {
    case permissionDenied
    case noDefaultCalendar

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "系统提醒权限未开启"
        case .noDefaultCalendar:
            return "系统未配置提醒日历"
        }
    }
}

// MARK: - 用户确认

final class ScheduleConsentPresenter {

    static func present(item: ScheduleItem, completion: @escaping (Bool) -> Void) {
        DispatchQueue.main.async {
            guard let top = Self.topViewController() else {
                completion(false)
                return
            }
            let alert = UIAlertController(
                title: "同步到系统日历？",
                message: "\(item.title)\n\(DateFormatter.scheduleTime.string(from: item.timestamp))",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel) { _ in
                completion(false)
            })
            alert.addAction(UIAlertAction(title: R.string.localizable.confirm(), style: .default) { _ in
                completion(true)
            })
            top.present(alert, animated: true)
        }
    }

    private static func topViewController(base: UIViewController? = nil) -> UIViewController? {
        let root = base ?? UIWindowHelper.topViewController
        if let nav = root as? UINavigationController {
            return topViewController(base: nav.visibleViewController)
        }
        if let tab = root as? UITabBarController {
            return topViewController(base: tab.selectedViewController)
        }
        if let presented = root?.presentedViewController {
            return topViewController(base: presented)
        }
        return root
    }
}

/// 日程提醒页面 ViewModel
final class ScheduleViewModel {

    /// 共享实例：AI 对话通过 Function Calling 创建/删除日程时写入同一数据源，日程页也读取该实例
    static let shared = ScheduleViewModel()

    // MARK: - 输出

    /// 过滤类型变化
    var filterChanged: Observable<ScheduleFilter> {
        filterRelay.asObservable().distinctUntilChanged()
    }

    /// 过滤后的日程列表
    var filteredItems: Observable<[ScheduleItem]> {
        Observable.combineLatest(itemsRelay.asObservable(), filterRelay.asObservable())
            .map { items, filter -> [ScheduleItem] in
                let result: [ScheduleItem]
                switch filter {
                case .all:
                    result = items
                case .planned:
                    result = items.filter { !$0.isExpired }
                case .expired:
                    result = items.filter { $0.isExpired }
                }
                // 按时间降序排列（最新的在上方）
                return result.sorted { $0.timestamp > $1.timestamp }
            }
            .distinctUntilChanged()
    }

    // MARK: - 状态

    /// 全量日程列表
    private let itemsRelay = BehaviorRelay<[ScheduleItem]>(value: [])
    /// 当前过滤类型
    private let filterRelay = BehaviorRelay<ScheduleFilter>(value: .all)

    init() {
        itemsRelay.accept(ScheduleDatabaseManager.shared.fetchAll())
    }

    // MARK: - 输入

    /// 切换过滤类型
    func applyFilter(_ filter: ScheduleFilter) {
        filterRelay.accept(filter)
    }

    /// 新增一条日程并持久化到当前用户数据库
    func add(item: ScheduleItem) {
        ScheduleDatabaseManager.shared.insert(item)
        var current = itemsRelay.value
        current.append(item)
        itemsRelay.accept(current)
        JLLogManager.logLevel(.DEBUG, content: "[ScheduleVM] 新增日程: \(item.title), 共 \(current.count) 条")
    }

    func reloadFromDatabase() {
        itemsRelay.accept(ScheduleDatabaseManager.shared.fetchAll())
        JLLogManager.logLevel(.DEBUG, content: "[ScheduleVM] 已从数据库重载日程")
    }

    /// 全量日程列表（AI 对话工具读取用）
    var allItems: [ScheduleItem] {
        itemsRelay.value
    }

    /// 按标题关键字删除日程（AI 对话删除用），返回删除条数
    @discardableResult
    func deleteItem(matching keyword: String) -> Int {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        var current = itemsRelay.value
        let matchedIDs = current
            .filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
            .map { $0.id }
        let deletedCount = ScheduleDatabaseManager.shared.deleteMatching(keyword: trimmed)
        current.removeAll { matchedIDs.contains($0.id) }
        itemsRelay.accept(current)
        JLLogManager.logLevel(.DEBUG, content: "[ScheduleVM] 按关键字删除日程: \(keyword), 删除 \(deletedCount) 条, 剩余 \(current.count) 条")
        return deletedCount
    }

    /// 删除指定日程
    func deleteItem(id: String) {
        var current = itemsRelay.value
        guard let index = current.firstIndex(where: { $0.id == id }) else { return }
        let title = current[index].title
        ScheduleDatabaseManager.shared.delete(id: id)
        current.remove(at: index)
        itemsRelay.accept(current)
        JLLogManager.logLevel(.DEBUG, content: "[ScheduleVM] 删除日程: \(title), 剩余 \(current.count) 条")
    }

    /// 更新系统提醒同步标识
    func setSystemReminderIdentifier(itemId: String, identifier: String?) {
        ScheduleDatabaseManager.shared.setSystemReminderIdentifier(itemId: itemId, identifier: identifier)
        var current = itemsRelay.value
        guard let index = current.firstIndex(where: { $0.id == itemId }) else { return }
        let updated = ScheduleItem(
            id: current[index].id,
            title: current[index].title,
            timestamp: current[index].timestamp,
            repeatRule: current[index].repeatRule,
            systemReminderIdentifier: identifier
        )
        current[index] = updated
        itemsRelay.accept(current)
    }
}
