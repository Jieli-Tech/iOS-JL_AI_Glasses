//
//  SimulAudioStore.swift
//  AITranslateDemo
//
//  Created by EzioChan on 2026/7/29.
//  Copyright  2026 www.zh-jieli.com. All rights reserved.
//

import Foundation

/// 同传音频文件管理器
class SimulAudioStore {

    static let audioDir: String = {
        let docs = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first!
        let dir = (docs as NSString).appendingPathComponent("SimulAudio")
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// 保存音频数据为 WAV 文件，返回绝对路径
    @discardableResult
    static func save(audioData: Data, format: String = "wav") -> String? {
        guard !audioData.isEmpty else { return nil }
        let filename = "\(UUID().uuidString).\(format)"
        let filePath = (audioDir as NSString).appendingPathComponent(filename)
        do {
            try audioData.write(to: URL(fileURLWithPath: filePath))
            return filePath
        } catch {
            print("[SimulAudioStore] Failed to write audio file: \(error)")
            return nil
        }
    }

    /// 删除指定音频文件
    static func delete(filePath: String) {
        guard !filePath.isEmpty else { return }
        try? FileManager.default.removeItem(atPath: filePath)
    }
}
