//
//  ChatToolExecutor.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/10.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation
import JLLogHelper
import RxSwift

// MARK: - 工具协议

/// Function Calling 工具抽象
protocol ChatTool {

    /// 工具名（与 Android DefaultTools.kt 保持一致）
    var name: String { get }

    /// 工具描述
    var toolDescription: String { get }

    /// JSON Schema 参数定义
    var jsonSchema: [String: Any] { get }

    /// 执行工具（实际函数由 App 执行）
    func execute(arguments: [String: Any]) -> Observable<ChatToolResult>
}

extension ChatTool {

    /// Responses API tools 元素
    func toolSchemaObject() -> [String: Any] {
        [
            "type": "function",
            "name": name,
            "description": toolDescription,
            "parameters": jsonSchema,
            "strict": true
        ]
    }
}

// MARK: - 注册表

/// 工具白名单注册表
final class ChatToolRegistry {

    private var tools: [ChatTool] = []

    func register(_ tool: ChatTool) {
        tools.append(tool)
    }

    func tool(named name: String) -> ChatTool? {
        tools.first { $0.name == name }
    }

    func schemas() -> [[String: Any]] {
        tools.map { $0.toolSchemaObject() }
    }
}

// MARK: - 执行器

/// 工具串行执行器（设备操作默认串行，避免并发冲突）
final class ChatToolExecutor {

    private let registry: ChatToolRegistry

    init(registry: ChatToolRegistry) {
        self.registry = registry
    }

    /// 串行执行一批工具调用，逐个回填 callId
    func execute(_ calls: [ChatToolCall]) -> Observable<[ChatToolResult]> {
        Observable.create { observer in
            let disposables = CompositeDisposable()
            var results: [ChatToolResult] = []
            var index = 0

            func runNext() {
                guard index < calls.count else {
                    observer.onNext(results)
                    observer.onCompleted()
                    return
                }
                let call = calls[index]
                index += 1
                guard let tool = self.registry.tool(named: call.name) else {
                    JLLogManager.logLevel(.WARN, content: "[AIChatTool] 未知工具 \(call.name)")
                    results.append(ChatToolResult(callId: call.id, content: "未知工具", attachments: []))
                    runNext()
                    return
                }
                let disposable = tool.execute(arguments: call.arguments)
                    .subscribe(onNext: { result in
                        results.append(ChatToolResult(
                            callId: call.id,
                            content: result.content,
                            attachments: result.attachments,
                            isTerminal: result.isTerminal
                        ))
                    }, onError: { error in
                        JLLogManager.logLevel(.ERROR, content: "[AIChatTool] 工具执行失败 \(call.name): \(error.localizedDescription)")
                        results.append(ChatToolResult(callId: call.id, content: "工具执行失败", attachments: []))
                        runNext()
                    }, onCompleted: {
                        runNext()
                    })
                _ = disposables.insert(disposable)
            }
            runNext()
            return disposables
        }
    }
}

// MARK: - Schema 常量

/// 默认工具 Schema（对齐 Design/大模型/Android/DefaultTools.kt）
enum DefaultChatToolSchemas {

    static func parse(_ json: String) -> [String: Any] {
        guard let data = json.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return ["type": "object", "properties": [:], "required": []]
        }
        return object
    }
}

// MARK: - 拍照工具

final class ChatTakePhotoTool: ChatTool {

    let name = "take_photo"
    let toolDescription = "调用摄像头拍照，识别并回答用户前方/眼前有什么东西。当用户说'拍照'、'我的前面是什么'、'帮我看看有什么'、'看一下'等视觉查看请求时调用。"
    let jsonSchema: [String: Any]

    private let capturePhoto: () -> Observable<ChatToolResult>

    init(capturePhoto: @escaping () -> Observable<ChatToolResult>) {
        self.capturePhoto = capturePhoto
        jsonSchema = DefaultChatToolSchemas.parse("""
        {"type":"object","properties":{"question":{"type":"string","description":"用户想通过拍照了解什么，如'前面是什么'、'看看有什么'"}},"required":[]}
        """)
    }

    func execute(arguments: [String: Any]) -> Observable<ChatToolResult> {
        capturePhoto()
    }
}

// MARK: - 设备录音工具

final class ChatStartRecordingTool: ChatTool {

    let name = "start_recording"
    let toolDescription = "开始设备录音（AI 录音）。当用户说'开始录音'、'打开录音'、'开启 AI 录音'、'录一段'等时调用。"
    let jsonSchema: [String: Any]

    private let startRecording: () -> Observable<String>

    init(startRecording: @escaping () -> Observable<String>) {
        self.startRecording = startRecording
        jsonSchema = DefaultChatToolSchemas.parse("""
        {"type":"object","properties":{},"required":[]}
        """)
    }

    func execute(arguments: [String: Any]) -> Observable<ChatToolResult> {
        startRecording().map { message in
            ChatToolResult(callId: "", content: message, attachments: [])
        }
    }
}

final class ChatStopRecordingTool: ChatTool {

    let name = "stop_recording"
    let toolDescription = "停止设备录音。当用户说'停止录音'、'结束录音'、'关闭录音'时调用。"
    let jsonSchema: [String: Any]

    private let stopRecording: () -> Observable<String>

    init(stopRecording: @escaping () -> Observable<String>) {
        self.stopRecording = stopRecording
        jsonSchema = DefaultChatToolSchemas.parse("""
        {"type":"object","properties":{},"required":[]}
        """)
    }

    func execute(arguments: [String: Any]) -> Observable<ChatToolResult> {
        stopRecording().map { message in
            ChatToolResult(callId: "", content: message, attachments: [])
        }
    }
}

// MARK: - 日程时间解析

/// 轻量日程时间解析：支持绝对格式与中文相对时间
enum ChatScheduleTimeParser {

    /// 解析自然语言时间为 Date；无法解析返回 nil
    static func parse(_ raw: String) -> Date? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = Calendar(identifier: .gregorian)
        let absoluteFormats = [
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd HH:mm",
            "yyyy/MM/dd HH:mm",
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm"
        ]
        for format in absoluteFormats {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) {
                return date
            }
        }

        let calendar = Calendar.current
        let now = Date()
        var dayOffset = 0
        var normalized = text

        if normalized.contains("后天") {
            dayOffset = 2
            normalized = normalized.replacingOccurrences(of: "后天", with: "")
        } else if normalized.contains("明天") || normalized.contains("明日") {
            dayOffset = 1
            normalized = normalized.replacingOccurrences(of: "明天", with: "")
                .replacingOccurrences(of: "明日", with: "")
        } else if normalized.contains("今天") || normalized.contains("今晚") {
            dayOffset = 0
            normalized = normalized.replacingOccurrences(of: "今天", with: "")
                .replacingOccurrences(of: "今晚", with: "")
        }

        var hourBias = 0
        if normalized.contains("凌晨") {
            hourBias = 0
            normalized = normalized.replacingOccurrences(of: "凌晨", with: "")
        } else if normalized.contains("早上") || normalized.contains("上午") {
            hourBias = 0
            normalized = normalized.replacingOccurrences(of: "早上", with: "")
                .replacingOccurrences(of: "上午", with: "")
        } else if normalized.contains("中午") {
            hourBias = 12
            normalized = normalized.replacingOccurrences(of: "中午", with: "")
        } else if normalized.contains("下午") {
            hourBias = 12
            normalized = normalized.replacingOccurrences(of: "下午", with: "")
        } else if normalized.contains("晚上") || normalized.contains("傍晚") {
            hourBias = 12
            normalized = normalized.replacingOccurrences(of: "晚上", with: "")
                .replacingOccurrences(of: "傍晚", with: "")
        }

        guard let (hour, minute) = extractClock(from: normalized) else {
            return nil
        }
        // 显式时间已经是 12 点时，不再叠加“中午/下午/晚上”的 12 小时偏移。
        // 例如“明天中午12:30”应解析为 12:30，而不是 00:30。
        let adjustedHour: Int
        if hourBias == 12 && hour >= 12 {
            adjustedHour = hour
        } else {
            adjustedHour = hourBias + hour
        }
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        components.day = (components.day ?? 1) + dayOffset
        components.hour = adjustedHour
        components.minute = minute
        guard var date = calendar.date(from: components) else { return nil }
        // 未指定"今天/明天"且时间已过时，默认顺延到明天
        if dayOffset == 0 && !(text.contains("今天") || text.contains("今晚")) && date <= now {
            date = calendar.date(byAdding: .day, value: 1, to: date) ?? date
        }
        return date
    }

    /// 提取 "HH:mm" / "X点" / "X点Y分" / "X点Y分Z"（分钟）
    private static func extractClock(from text: String) -> (hour: Int, minute: Int)? {
        let digits = text.replacingOccurrences(of: "：", with: ":")
        if let colonRange = digits.range(of: ":") {
            let hourText = String(digits[..<colonRange.lowerBound])
            let minuteText = String(digits[colonRange.upperBound...])
            if let hour = Int(hourText), let minute = Int(minuteText.prefix(2)), (0...23).contains(hour), (0...59).contains(minute) {
                return (hour, minute)
            }
        }
        // X点 / X点Y分
        let patterns = ["(\\d{1,2})点(\\d{1,2})?分?", "(\\d{1,2})点(\\d{1,2})?"]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
               let hourRange = Range(match.range(at: 1), in: text),
               let hour = Int(text[hourRange]) {
                var minute = 0
                if match.numberOfRanges > 2,
                   let minuteRange = Range(match.range(at: 2), in: text),
                   let parsedMinute = Int(text[minuteRange]) {
                    minute = parsedMinute
                }
                if (0...23).contains(hour), (0...59).contains(minute) {
                    return (hour, minute)
                }
            }
        }
        return nil
    }

    /// 格式化时间用于工具返回消息
    static func format(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }
}

// MARK: - 日程工具

/// 添加日程工具：绑定 ScheduleViewModel.shared
final class ChatAddScheduleTool: ChatTool {

    let name = "add_schedule"
    let toolDescription = "添加日程/提醒事项。当用户要求'提醒我...'、'明天X点叫我'、'设个日程'等时调用。"
    let jsonSchema: [String: Any]

    init() {
        jsonSchema = DefaultChatToolSchemas.parse("""
        {"type":"object","properties":{"event":{"type":"string","description":"提醒的事件内容，例如'开会'、'喝水'、'接孩子'"},"time":{"type":"string","description":"提醒时间，支持自然语言，如'明天早上8点'、'2025-03-15 09:00'、'每周一10点'"},"repeat":{"type":"string","enum":["none","daily","weekly","monthly","weekday"],"description":"是否重复：none=不重复（默认），daily=每天，weekly=每周，monthly=每月，weekday=工作日"}},"required":["event","time"]}
        """)
    }

    func execute(arguments: [String: Any]) -> Observable<ChatToolResult> {
        guard let event = arguments["event"] as? String, !event.isEmpty,
              let timeText = arguments["time"] as? String, !timeText.isEmpty else {
            return Observable.just(ChatToolResult(callId: "", content: "缺少日程内容或时间，请向用户追问", attachments: []))
        }
        guard let date = ChatScheduleTimeParser.parse(timeText) else {
            return Observable.just(ChatToolResult(callId: "", content: "无法解析时间：\(timeText)，请向用户追问具体的日期和时间", attachments: []))
        }
        let item = ScheduleItem(
            id: UUID().uuidString,
            title: event,
            timestamp: date,
            repeatRule: Self.repeatRule(from: arguments["repeat"] as? String)
        )
        ScheduleViewModel.shared.add(item: item)
        return Observable<ChatToolResult>.create { observer in
            ScheduleConsentPresenter.present(item: item) { agreed in
                guard agreed else {
                    let message = "已添加日程：\(event)，时间 \(ChatScheduleTimeParser.format(date))"
                    JLLogManager.logLevel(.DEBUG, content: "[AIChatTool] \(message)")
                    observer.onNext(ChatToolResult(callId: "", content: message, attachments: []))
                    observer.onCompleted()
                    return
                }
                SystemReminderSyncer.shared.sync(item: item) { result in
                    let message: String
                    switch result {
                    case .success(let identifier):
                        ScheduleViewModel.shared.setSystemReminderIdentifier(itemId: item.id, identifier: identifier)
                        message = "已添加日程并同步到系统日历：\(event)，时间 \(ChatScheduleTimeParser.format(date))"
                    case .failure(let error):
                        message = "已添加日程，但系统日历同步失败：\(event)，原因 \(error.localizedDescription)"
                    }
                    JLLogManager.logLevel(.DEBUG, content: "[AIChatTool] \(message)")
                    observer.onNext(ChatToolResult(callId: "", content: message, attachments: []))
                    observer.onCompleted()
                }
            }
            return Disposables.create()
        }
    }

    private static func repeatRule(from raw: String?) -> ScheduleRepeat {
        switch raw?.lowercased() {
        case "daily":
            return .daily
        case "weekly":
            return .weekly
        case "monthly":
            return .monthly
        case "weekday":
            // 工程日程暂无"工作日"枚举，按每周近似处理
            return .weekly
        default:
            return .none
        }
    }
}

/// 删除日程工具：按标题关键字匹配 ScheduleViewModel.shared
final class ChatDeleteScheduleTool: ChatTool {

    let name = "delete_schedule"
    let toolDescription = "删除/取消日程提醒事项。当用户说'删除提醒'、'取消提醒'、'删掉日程'、'取消明天X点的提醒'等时调用。"
    let jsonSchema: [String: Any]

    init() {
        jsonSchema = DefaultChatToolSchemas.parse("""
        {"type":"object","properties":{"event":{"type":"string","description":"要删除的提醒事件内容，例如'开会'、'喝水'、'接孩子'"},"time":{"type":"string","description":"要删除的提醒时间，支持自然语言，如'明天早上8点'、'每周一10点'"}},"required":[]}
        """)
    }

    func execute(arguments: [String: Any]) -> Observable<ChatToolResult> {
        guard let event = arguments["event"] as? String, !event.isEmpty else {
            return Observable.just(ChatToolResult(callId: "", content: "缺少要删除的日程内容，请向用户追问", attachments: []))
        }
        let count = ScheduleViewModel.shared.deleteItem(matching: event)
        let message = count > 0 ? "已删除 \(count) 条相关日程：\(event)" : "未找到相关日程：\(event)"
        JLLogManager.logLevel(.DEBUG, content: "[AIChatTool] \(message)")
        return Observable.just(ChatToolResult(callId: "", content: message, attachments: []))
    }
}

// MARK: - 播放控制工具

final class ChatControlPlaybackTool: ChatTool {

    let name = "control_playback"
    let toolDescription = "控制音乐/视频播放：播放、暂停、上一首、下一首。"
    let jsonSchema: [String: Any]

    private let controlPlayback: (String) -> Observable<ChatToolResult>

    init(controlPlayback: @escaping (String) -> Observable<ChatToolResult>) {
        self.controlPlayback = controlPlayback
        jsonSchema = DefaultChatToolSchemas.parse("""
        {"type":"object","properties":{"action":{"type":"string","enum":["play","pause","next","previous"],"description":"播放控制指令：play=播放/继续，pause=暂停，next=下一首/下一集，previous=上一首/上一集"}},"required":["action"]}
        """)
    }

    func execute(arguments: [String: Any]) -> Observable<ChatToolResult> {
        guard let action = arguments["action"] as? String else {
            return Observable.just(ChatToolResult(callId: "", content: "缺少播放控制动作", attachments: []))
        }
        return controlPlayback(action)
    }
}

// MARK: - 音量 / 播放 工具（占位）

final class ChatUnsupportedTool: ChatTool {

    let name: String
    let toolDescription: String
    let jsonSchema: [String: Any]

    init(name: String, toolDescription: String, schemaJSON: String) {
        self.name = name
        self.toolDescription = toolDescription
        jsonSchema = DefaultChatToolSchemas.parse(schemaJSON)
    }

    func execute(arguments: [String: Any]) -> Observable<ChatToolResult> {
        // TODO: 绑定现有设备音量/播放/日程模块闭环；未绑定时返回设备暂不支持，交由 LLM 生成说明
        Observable.just(ChatToolResult(callId: "", content: "设备暂不支持该操作", attachments: []))
    }
}

// MARK: - 默认工具装配

enum DefaultChatTools {

    static func registerAll(registry: ChatToolRegistry,
                            capturePhoto: @escaping () -> Observable<ChatToolResult>,
                            controlPlayback: @escaping (String) -> Observable<ChatToolResult>,
                            startRecording: @escaping () -> Observable<String>,
                            stopRecording: @escaping () -> Observable<String>) {
        registry.register(ChatTakePhotoTool(capturePhoto: capturePhoto))
        registry.register(ChatStartRecordingTool(startRecording: startRecording))
        registry.register(ChatStopRecordingTool(stopRecording: stopRecording))
        // 录像工具暂不注册：录像占麦克风，且当前无任何 App 侧停止入口，
        // 一旦从对话唤起将无法停止。待产品定义录像的停止入口后再挂载。
        registry.register(ChatUnsupportedTool(
            name: "adjust_volume",
            toolDescription: "调节设备音量大小。当用户说'声音大一点'、'声音小一点'、'调大音量'、'调小音量'、'调整音量'等音量控制请求时调用。",
            schemaJSON: """
            {"type":"object","properties":{"direction":{"type":"string","enum":["increase","decrease"],"description":"增大还是减小音量：'声音大一点'为 increase，'声音小一点'为 decrease"},"step":{"type":"integer","description":"调整幅度百分比，默认 10；用户说'大很多/小很多'时可取 20-30"}},"required":["direction"]}
            """
        ))
        registry.register(ChatControlPlaybackTool(controlPlayback: controlPlayback))
        registry.register(ChatAddScheduleTool())
        registry.register(ChatDeleteScheduleTool())
    }
}
