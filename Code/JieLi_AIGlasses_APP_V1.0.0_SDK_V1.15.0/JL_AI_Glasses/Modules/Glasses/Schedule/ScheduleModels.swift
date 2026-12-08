//
//  ScheduleModels.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/1.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import RswiftResources

// MARK: - 日程数据模型

/// 日程数据项
struct ScheduleItem: Equatable {
    /// 唯一标识
    let id: String
    /// 日程标题
    let title: String
    /// 提醒时间
    let timestamp: Date
    /// 重复规则（默认不重复；AI 对话创建日程时写入）
    let repeatRule: ScheduleRepeat
    /// 已同步到系统提醒事项后的唯一标识；未同步时为 nil
    let systemReminderIdentifier: String?

    /// 是否已过期
    var isExpired: Bool {
        timestamp <= Date()
    }

    init(id: String,
         title: String,
         timestamp: Date,
         repeatRule: ScheduleRepeat = .none,
         systemReminderIdentifier: String? = nil) {
        self.id = id
        self.title = title
        self.timestamp = timestamp
        self.repeatRule = repeatRule
        self.systemReminderIdentifier = systemReminderIdentifier
    }
}

// MARK: - 过滤类型

/// 日程过滤类型（对应过滤栏三个 Tab）
enum ScheduleFilter: Int, CaseIterable {
    /// 全部
    case all
    /// 计划中
    case planned
    /// 已过期
    case expired

    var title: String {
        switch self {
        case .all:
            return R.string.localizable.all()
        case .planned:
            return R.string.localizable.planned()
        case .expired:
            return R.string.localizable.expired()
        }
    }
}

// MARK: - 重复类型

/// 日程重复类型（对应重复选择弹窗选项）
enum ScheduleRepeat: Int, CaseIterable {
    /// 不重复
    case none
    /// 每小时
    case hourly
    /// 每天
    case daily
    /// 每周
    case weekly
    /// 每月
    case monthly

    var title: String {
        switch self {
        case .none:
            return R.string.localizable.noRepeat()
        case .hourly:
            return R.string.localizable.hourly()
        case .daily:
            return R.string.localizable.daily()
        case .weekly:
            return R.string.localizable.weekly()
        case .monthly:
            return R.string.localizable.monthly()
        }
    }
}

// MARK: - 时间格式化

extension DateFormatter {
    /// 当前系统语言是否为中文
    private static var isChineseLanguage: Bool {
        Locale.current.languageCode == "zh"
    }

    /// 日程列表时间格式：中文 "5月10日 周日 20:30"，其他语言随系统本地化（如 "Sun, May 10, 20:30"）
    static let scheduleTime: DateFormatter = {
        let formatter = DateFormatter()
        if isChineseLanguage {
            formatter.locale = Locale(identifier: "zh_CN")
            formatter.dateFormat = "M月d日 EEE HH:mm"
        } else {
            formatter.locale = Locale.current
            formatter.setLocalizedDateFormatFromTemplate("MdEHm")
        }
        return formatter
    }()

    /// 新建日程时间格式：中文 "9月1日 06:00"，其他语言随系统本地化（如 "Sep 1, 06:00"）
    static let scheduleShortTime: DateFormatter = {
        let formatter = DateFormatter()
        if isChineseLanguage {
            formatter.locale = Locale(identifier: "zh_CN")
            formatter.dateFormat = "M月d日 HH:mm"
        } else {
            formatter.locale = Locale.current
            formatter.setLocalizedDateFormatFromTemplate("MdHM")
        }
        return formatter
    }()
}
