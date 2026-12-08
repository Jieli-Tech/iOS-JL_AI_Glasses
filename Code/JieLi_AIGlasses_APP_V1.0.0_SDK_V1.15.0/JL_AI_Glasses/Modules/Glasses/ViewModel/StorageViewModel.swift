//Created by EzioChan on 2026/7/28.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import Foundation
import RxSwift
import RxCocoa
import JL_BLEKit
import JLDialUnit
import JLLogHelper

struct StorageInfo {
    let totalBytes: UInt64; let usedBytes: UInt64; let freeBytes: UInt64
    var percentage: CGFloat { guard totalBytes > 0 else { return 0 }; return CGFloat(usedBytes) / CGFloat(totalBytes) }
    var usedFormatted: String { formatBytes(usedBytes) }
    var freeFormatted: String { formatBytes(freeBytes) }
    var totalFormatted: String { formatBytes(totalBytes) }
    private func formatBytes(_ bytes: UInt64) -> String {
        if bytes >= 1024 * 1024 * 1024 {
            let gb = Double(bytes) / (1024.0 * 1024.0 * 1024.0)
            if gb >= 10 { return String(format: "%.0f GB", gb) }
            if gb >= 1 { return String(format: "%.1f GB", gb) }
            return String(format: "%.2f GB", gb)
        } else if bytes >= 1024 * 1024 {
            return String(format: "%.1f MB", Double(bytes) / (1024.0 * 1024.0))
        } else { return String(format: "%.0f KB", Double(bytes) / 1024.0) }
    }
}

final class StorageViewModel {
    let storageInfo = BehaviorRelay<StorageInfo?>(value: nil)
    let isLoading = BehaviorRelay<Bool>(value: false)
    let errorMessage = PublishRelay<String>()
    private var dialUnitMgr: JLDialUnitMgr?

    func load(with manager: JL_ManagerM) {
        guard !isLoading.value else { return }
        isLoading.accept(true)
        let mgr = JLDialUnitMgr(manager: manager) { [weak self] error in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if let error = error {
                    JLLogManager.logLevel(.DEBUG, content: "[StorageVM] init failed: \(error.localizedDescription)")
                    self.isLoading.accept(false); self.errorMessage.accept(error.localizedDescription)
                    return
                }
                self.fetchStorageInfo(with: manager)
            }
        }
        self.dialUnitMgr = mgr
    }

    private func fetchStorageInfo(with manager: JL_ManagerM) {
        guard let mgr = dialUnitMgr else {
            isLoading.accept(false); errorMessage.accept("DialUnitMgr not available"); return
        }
        mgr.currentFlaghOpMgr.flashGetInfoMode(manager) { [weak self] flashModel, flashError in
            guard let self = self else { return }
            if let flashError = flashError {
                DispatchQueue.main.async { self.isLoading.accept(false); self.errorMessage.accept(flashError.localizedDescription) }
                return
            }
            let totalBytes = UInt64(flashModel?.mFlashSize ?? 0)
            mgr.getRemainingSpace { [weak self] freeSize, remainingError in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.isLoading.accept(false)
                    if let remainingError = remainingError {
                        self.errorMessage.accept(remainingError.localizedDescription)
                        return
                    }
                    let freeBytes = UInt64(freeSize)
                    let usedBytes = totalBytes > freeBytes ? totalBytes - freeBytes : 0
                    self.storageInfo.accept(StorageInfo(totalBytes: totalBytes, usedBytes: usedBytes, freeBytes: freeBytes))
                    JLLogManager.logLevel(.DEBUG, content: "[StorageVM] 获取存储信息成功 total=\(totalBytes) used=\(usedBytes) free=\(freeBytes)")
                }
            }
        }
    }
}
