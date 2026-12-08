//
//  RecordFileName8dot3.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/2.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 设备端录音文件 8.3 短文件名解析 / 编码工具
///
/// 短文件名结构：`类型(1字节) + 时间(7字节 base36) + "." + 扩展名(3字节)`
/// 例：`L0IDEFXX.REC` 表示 2026-08-27 15:52:53 的现场录音。
/// 规范文档：`JL_BLEKit/Docs/record-file-8dot3-naming-spec.md`
enum RecordFileName8dot3 {

    /// 录音类型字节
    enum Kind: UInt8 {
        /// 现场录音（Live），对应旧前缀 LREC
        case live = 76 // 'L'
        /// 通话录音（Call），对应旧前缀 CREC
        case call = 67 // 'C'

        var character: Character {
            Character(UnicodeScalar(rawValue))
        }

        /// 映射到 App 侧录音列表类型
        var recordType: AITranslateRecordType {
            switch self {
            case .live:
                return .onSite
            case .call:
                return .call
            }
        }
    }

    /// 解析结果
    struct ParsedInfo {
        /// 录音类型字节
        let kind: Kind
        /// 4 字节位段时间戳原始值
        let timestamp: UInt32
        /// 录音创建时间（设备端本地时区）
        let creationDate: Date
        /// 不含扩展名的文件名主体，如 `L0IDEFXX`
        let baseName: String
    }

    private static let base36Alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    /// 类型字节之后的时间字段起始下标
    private static let timestampStartIndex = 1
    /// 时间字段定宽 7 字节
    private static let timestampLength = 7
    /// 文件名主体最小长度 = 类型(1) + 时间(7)
    private static let minimumBodyLength = 8
    /// 位段年字段基准年
    private static let baseYear = 2010

    // MARK: - 解析

    /// 解析 8.3 短文件名（如 `L0IDEFXX.REC`），不合法返回 nil
    static func parse(_ fileName: String) -> ParsedInfo? {
        let baseName = (fileName as NSString).deletingPathExtension
        let body = baseName.uppercased()
        guard body.count >= minimumBodyLength else { return nil }
        let chars = Array(body)
        guard let first = chars.first,
              let ascii = first.asciiValue,
              let kind = Kind(rawValue: ascii) else { return nil }
        let tsString = String(chars[timestampStartIndex..<(timestampStartIndex + timestampLength)])
        guard let ts = decodeTimestamp36(tsString) else { return nil }
        guard let date = date(fromTimestamp: ts) else { return nil }
        return ParsedInfo(kind: kind, timestamp: ts, creationDate: date, baseName: baseName)
    }

    /// 7 位 base36 -> 4 字节时间戳；非法字符或超范围返回 nil
    static func decodeTimestamp36(_ string: String) -> UInt32? {
        var value: UInt64 = 0
        for char in string.uppercased() {
            guard let digit = base36Alphabet.firstIndex(of: char) else { return nil }
            value = value * 36 + UInt64(digit)
            guard value <= 0xFFFFFFFF else { return nil }
        }
        return UInt32(value)
    }

    /// 4 字节位段时间戳 -> 时间分量（year = baseYear + year_off）
    static func unpackTimestamp(_ ts: UInt32) -> (year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int) {
        (
            year: Int((ts >> 26) & 0x3F) + baseYear,
            month: Int((ts >> 22) & 0x0F),
            day: Int((ts >> 17) & 0x1F),
            hour: Int((ts >> 12) & 0x1F),
            minute: Int((ts >> 6) & 0x3F),
            second: Int(ts & 0x3F)
        )
    }

    /// 4 字节位段时间戳 -> Date（设备端本地时区）
    static func date(fromTimestamp ts: UInt32) -> Date? {
        let comps = unpackTimestamp(ts)
        var dateComponents = DateComponents()
        dateComponents.year = comps.year
        dateComponents.month = comps.month
        dateComponents.day = comps.day
        dateComponents.hour = comps.hour
        dateComponents.minute = comps.minute
        dateComponents.second = comps.second
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        return calendar.date(from: dateComponents)
    }

    // MARK: - 编码

    /// 时间分量 -> 4 字节位段时间戳；分量超范围返回 nil
    static func packTimestamp(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int) -> UInt32? {
        let yearOff = year - baseYear
        guard (0...63).contains(yearOff),
              (1...12).contains(month),
              (1...31).contains(day),
              (0...24).contains(hour),
              (0...60).contains(minute),
              (0...60).contains(second) else { return nil }
        return (UInt32(yearOff) << 26)
            | (UInt32(month) << 22)
            | (UInt32(day) << 17)
            | (UInt32(hour) << 12)
            | (UInt32(minute) << 6)
            | UInt32(second)
    }

    /// 4 字节时间戳 -> 7 位大写 base36（定宽，左侧补 '0'）
    static func encodeTimestamp36(_ value: UInt32) -> String {
        var rest = value
        var chars = [Character](repeating: "0", count: timestampLength)
        for index in stride(from: timestampLength - 1, through: 0, by: -1) {
            chars[index] = base36Alphabet[Int(rest % 36)]
            rest /= 36
        }
        return String(chars)
    }

    /// 拼装完整文件名：类型字节 + 7 位 base36 + "." + 扩展名
    static func buildFileName(kind: Kind, timestamp: UInt32, ext: String = "REC") -> String {
        "\(kind.character)\(encodeTimestamp36(timestamp)).\(ext.uppercased())"
    }
}
