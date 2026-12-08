//  Created by EzioChan on 2026/7/28.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import UIKit
import RswiftResources
import JL_BLEKit
import RxSwift
import RxCocoa

struct AboutDeviceRow {
    let title: String; let value: String; let hasArrow: Bool
}
struct AboutDeviceSection {
    let rows: [AboutDeviceRow]
}

class AboutDeviceViewModel {
    private(set) var sections: [AboutDeviceSection] = []
    let storageVM = StorageViewModel()
    private var storageBindDisposable: Disposable?
    var onStorageUpdated: (() -> Void)?

    init() { buildSections(); preloadStorage() }

    func preloadStorage() {
        guard let uuid = BleManager.shared.activeDeviceUUID,
              let mgr = BleManager.shared.node(for: uuid)?.assistManager.mCmdManager else { return }
        storageVM.load(with: mgr)
    }

    private func buildSections() {
        let activeUUID = BleManager.shared.activeDeviceUUID
        let deviceModel: JLModel_Device? = {
            guard let uuid = activeUUID else { return nil }
            return BleManager.shared.deviceInfo(for: uuid)
        }()
        let deviceName: String = {
            guard let uuid = activeUUID,
                  let entity = BleManager.shared.connectedDevices.first(where: { $0.mUUID == uuid })
            else { return "--" }
            return entity.mPeripheral?.name ?? entity.mItem
        }()
        let firmwareVersion = deviceModel?.versionFirmware ?? "--"
        let btAddress = deviceModel?.btAddr ?? "--"
        let license = deviceModel?.license ?? "--"
        let pidvid = deviceModel?.pidvid ?? "--"
        let modelName: String = {
            guard let model = deviceModel else { return "JL Glass L1" }
            switch model.sdkType { case .typeManifestEarphone: return "JL Glass"; default: return "JL Glass L1" }
        }()
        let storageText: String = {
            guard let card = deviceModel?.cardInfo, card.hasStorageCard() else { return "--" }
            return "--"
        }()
        let deviceInfoRows = [
            AboutDeviceRow(title: R.string.localizable.deviceName(), value: deviceName, hasArrow: true),
            AboutDeviceRow(title: R.string.localizable.deviceModel(), value: modelName, hasArrow: false),
            AboutDeviceRow(title: R.string.localizable.modelNumber(), value: pidvid, hasArrow: false),
            AboutDeviceRow(title: R.string.localizable.serialNumber(), value: license, hasArrow: false),
            AboutDeviceRow(title: R.string.localizable.snCode(), value: btAddress, hasArrow: false),
        ]
        let systemInfoRows = [
            AboutDeviceRow(title: R.string.localizable.systemName(), value: "JL OS", hasArrow: false),
            AboutDeviceRow(title: R.string.localizable.systemVersion(), value: firmwareVersion, hasArrow: false),
        ]
        let storageRows = [
            AboutDeviceRow(title: R.string.localizable.storageSpace(), value: storageText, hasArrow: true),
        ]
        sections = [
            AboutDeviceSection(rows: deviceInfoRows),
            AboutDeviceSection(rows: systemInfoRows),
            AboutDeviceSection(rows: storageRows),
        ]
        bindStorageText()
    }

    private func bindStorageText() {
        storageBindDisposable = storageVM.storageInfo.observe(on: MainScheduler.instance).subscribe(onNext: { [weak self] info in
            guard let self = self, let info = info else { return }
            var sections = self.sections
            if sections.count >= 3, sections[2].rows.count >= 1 {
                let updatedRow = AboutDeviceRow(
                    title: sections[2].rows[0].title,
                    value: "\(info.usedFormatted)/\(info.totalFormatted)",
                    hasArrow: true
                )
                sections[2] = AboutDeviceSection(rows: [updatedRow])
                self.sections = sections
                self.onStorageUpdated?()
            }
        })
    }
}
