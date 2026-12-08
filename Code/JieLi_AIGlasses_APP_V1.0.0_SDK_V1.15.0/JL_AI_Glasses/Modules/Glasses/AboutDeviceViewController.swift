//  Created by EzioChan on 2026/7/28.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.

import UIKit
import RswiftResources
import SnapKit
import RxSwift
import RxCocoa
import JL_BLEKit
import JLLogHelper

class AboutDeviceViewController: BaseViewController {
    private let tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.sectionHeaderHeight = 0
        tableView.sectionFooterHeight = 12
        tableView.contentInset = .init(top: 12, left: 0, bottom: 12, right: 0)
        tableView.register(AboutDeviceCell.self,
            forCellReuseIdentifier: "AboutDeviceCell")
        tableView.contentInsetAdjustmentBehavior = .never
        return tableView
    }()
    private var viewModel = AboutDeviceViewModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation(); setupUI(); setupTableView(); setupStorageCallback()
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tabBarController?.tabBar.isHidden = true
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        tabBarController?.tabBar.isHidden = false
    }

    private func setupNavigation() {
        navigationView.title = R.string.localizable.aboutThisDevice()
    }
    private func setupUI() {
        view.backgroundColor = .eHex("#F4F8FB")
        view.addSubview(tableView)
        tableView.snp.makeConstraints {
            $0.top.equalTo(navigationView.snp.bottom)
            $0.left.right.bottom.equalToSuperview().inset(12)
        }
    }
    private func setupTableView() {
        tableView.dataSource = self
        tableView.delegate = self
    }
    private func setupStorageCallback() {
        viewModel.onStorageUpdated = { [weak self] in
            self?.tableView.reloadData()
        }
    }
}

extension AboutDeviceViewController: UITableViewDataSource {
    func numberOfSections(in tableView: UITableView) -> Int { viewModel.sections.count }
    func tableView(
        _ tableView: UITableView,
        numberOfRowsInSection section: Int
    ) -> Int {
        viewModel.sections[section].rows.count
    }
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: "AboutDeviceCell", for: indexPath
        ) as? AboutDeviceCell else {
            return UITableViewCell()
        }
        let section = viewModel.sections[indexPath.section]; let row = section.rows[indexPath.row]
        let position: AboutDeviceCellPosition = {
            let count = section.rows.count
            if count == 1 { return .solo }
            if indexPath.row == 0 { return .top }
            if indexPath.row == count - 1 { return .bottom }
            return .middle
        }()
        cell.configure(with: row, position: position); return cell
    }
}

extension AboutDeviceViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat { 52 }
    func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        UIView()
    }
    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        section == viewModel.sections.count - 1 ? 0 : 12
    }
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        if indexPath.section == 0, indexPath.row == 0 { showRenameView() }
        if indexPath.section == 2, indexPath.row == 0 {
            let storageVC = StorageViewController(viewModel: viewModel.storageVM)
            storageVC.hidesBottomBarWhenPushed = true
            navigationController?.pushViewController(storageVC, animated: true)
        }
    }
    private func showRenameView() {
        guard let uuid = BleManager.shared.activeDeviceUUID else { return }
        let deviceName: String = {
            let device = BleManager.shared.connectedDevices.first { $0.mUUID == uuid }
            return device?.mPeripheral?.name ?? device?.mItem ?? "--"
        }()
        let renameView = DeviceRenameView()
        renameView.configure(name: deviceName)
        renameView.onRenameSuccess = { [weak self] in
            self?.viewModel = AboutDeviceViewModel()
            self?.setupStorageCallback()
            self?.tableView.reloadData()
        }
        renameView.show()
    }
}
