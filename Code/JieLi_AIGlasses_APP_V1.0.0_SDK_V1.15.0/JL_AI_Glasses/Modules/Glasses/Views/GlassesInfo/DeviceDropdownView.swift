//
//  DeviceDropdownView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/19.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import RxSwift
import RxCocoa
import JL_BLEKit
import JLLogHelper

/// 设备下拉选择视图
/// 点击设备选择按钮后从顶部向下展开，显示历史设备列表
class DeviceDropdownView: BaseView {

    // MARK: - 回调
    var onDeviceSelected: ((JL_EntityM) -> Void)?
    var onAddDevice: (() -> Void)?
    var onDismiss: (() -> Void)?
    var onDeviceUnpaired: (() -> Void)?
    var onShowUnpairAlert: ((JL_EntityM) -> Void)?
    var onShowDeleteAlert: ((JL_EntityM) -> Void)?

    // MARK: - 常量
    private let maxVisibleCells = 5
    private let cellHeight: CGFloat = 64
    private let addButtonHeight: CGFloat = 56
    private let containerCornerRadius: CGFloat = 12
    private let animationDuration: TimeInterval = 0.25

    // MARK: - 子视图
    
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        label.textColor = .eHex("#242424")
        label.text = R.string.localizable.myDevices()
        return label
    }()

    private let backgroundMaskView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.3)
        view.alpha = 0
        return view
    }()

    private let containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#F8FAFC")
        view.layer.cornerRadius = 12
        view.layer.shadowColor = UIColor.black.cgColor
        view.layer.shadowOffset = CGSize(width: 0, height: 2)
        view.layer.shadowOpacity = 0.12
        view.layer.shadowRadius = 8
        view.clipsToBounds = false
        return view
    }()

    private let tableView: UITableView = {
        let table = UITableView(frame: .zero, style: .plain)
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.rowHeight = 68
        table.showsVerticalScrollIndicator = false
        table.delaysContentTouches = false
        table.canCancelContentTouches = true
        table.register(DeviceDropdownCell.self, forCellReuseIdentifier: DeviceDropdownCell.reuseIdentifier)
        return table
    }()

    private let addDeviceButton: InsetButton = {
        let btn = InsetButton(type: .custom)
        btn.backgroundColor = .eHex("#3D9AFF")
        btn.layer.cornerRadius = 22

        // 左图右字布局
        let icon = R.image.glasses_icon_add()?.withRenderingMode(.alwaysTemplate)
        btn.setImage(icon, for: .normal)
        btn.tintColor = .white
        btn.setTitle(R.string.localizable.addGlasses(), for: .normal)
        btn.setTitleColor(.white, for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        btn.imageView?.contentMode = .scaleAspectFit

        // 调整图片和文字位置
        btn.imageTitleSpacing = 4

        return btn
    }()

    // MARK: - 数据
    private let devicesRelay = BehaviorRelay<[JL_EntityM]>(value: [])
    private let activeDeviceUUID = BehaviorRelay<String?>(value: nil)
    private let connectionStates = BehaviorRelay<[String: JL_EntityM_Status]>(value: [:])

    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        backgroundColor = .clear

        addSubview(backgroundMaskView)
        addSubview(containerView)
        containerView.addSubview(titleLabel)
        containerView.addSubview(tableView)
        containerView.addSubview(addDeviceButton)

        backgroundMaskView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        // containerView 位置由外部调用方通过 frame 或约束设置
        containerView.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.left.right.equalToSuperview()
        }
        
        titleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(16)
            make.top.equalToSuperview()
        }

        tableView.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(10)
            make.left.right.equalToSuperview()
            make.height.equalTo(0)
            make.bottom.equalTo(addDeviceButton.snp.top).offset(-18)
        }

        addDeviceButton.snp.makeConstraints { make in
            make.top.equalTo(tableView.snp.bottom).offset(18)
            make.left.equalToSuperview().inset(12)
            make.right.equalToSuperview().inset(12)
            make.bottom.equalToSuperview().inset(32)
            make.height.equalTo(44)
        }

        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(backgroundTapped))
        backgroundMaskView.addGestureRecognizer(tapGesture)

        bindTableView()
        bindAddButton()
        bindConnectionState()
    }

    // MARK: - RxSwift 绑定
    private func bindTableView() {
        // 使用 combineLatest 监听所有数据源变化，自动刷新表格
        // 将设备列表与状态合并为一个可观察序列
        let dataSource = Observable.combineLatest(devicesRelay, activeDeviceUUID, connectionStates)
            .observe(on: MainScheduler.instance)
            .share(replay: 1)

        // 绑定数据到表格 - 使用 devicesRelay 作为主数据源，在 cell 配置时获取最新状态
        devicesRelay
            .bind(to: tableView.rx.items(cellIdentifier: DeviceDropdownCell.reuseIdentifier, cellType: DeviceDropdownCell.self)) { [weak self] indexPath, device, cell in
                guard let self = self else { return }
                let isActive = device.mUUID == self.activeDeviceUUID.value
                let connectionState = self.connectionStates.value[device.mUUID]
                cell.configure(with: device, isActive: isActive, connectionState: connectionState)
            }
            .disposed(by: disposeBag)

        // 监听 activeDeviceUUID 和 connectionStates 变化时刷新表格
        Observable.combineLatest(activeDeviceUUID, connectionStates)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] _, _ in
                self?.tableView.reloadData()
            })
            .disposed(by: disposeBag)

        // 监听数据源变化更新高度
        dataSource
            .subscribe(onNext: { [weak self] _, _, _ in
                self?.updateContainerHeight()
            })
            .disposed(by: disposeBag)

        // 使用 RxSwift 处理单元格选择
        tableView.rx.itemSelected
            .subscribe(onNext: { [weak self] indexPath in
                guard let self = self else { return }
                let devices = self.devicesRelay.value
                guard indexPath.row < devices.count else { return }
                let selectedDevice = devices[indexPath.row]

                // 单设备模式：如果选择的是未连接设备，需要先断开当前已连接设备
                if BleManager.shared.isSingleDeviceMode {
                    let isConnected = self.connectionStates.value[selectedDevice.mUUID] == .paired
                    if !isConnected {
                        // 获取当前已连接的设备
                        let connectedDevices = BleManager.shared.connectedDevices
                        if let currentDevice = connectedDevices.first {
                            let currentName = currentDevice.mPeripheral?.name ?? currentDevice.mItem
                            let newName = selectedDevice.mPeripheral?.name ?? selectedDevice.mItem
                            JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 单设备模式: 先断开 \(currentName)，再连接 \(newName)")
                            // 断开当前设备
                            BleManager.shared.disconnect(currentDevice)
                        }
                    }
                }

                // 传递选中的设备（已连接设备有 mPeripheral，未连接设备没有）
                self.onDeviceSelected?(selectedDevice)
                self.dismiss()
            })
            .disposed(by: disposeBag)

        // 添加长按手势到 tableView
        let longPressGesture = UILongPressGestureRecognizer(target: self, action: #selector(handleTableViewLongPress(_:)))
        longPressGesture.minimumPressDuration = 0.5
        longPressGesture.cancelsTouchesInView = true
        tableView.addGestureRecognizer(longPressGesture)

        // 确保长按手势优先于点击事件，避免误触发短按
        if let tapGesture = tableView.gestureRecognizers?.first(where: { $0 is UITapGestureRecognizer }) {
            tapGesture.require(toFail: longPressGesture)
        }
    }

    /// 处理 tableView 长按事件
    @objc private func handleTableViewLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }

        let point = gesture.location(in: tableView)
        guard let indexPath = tableView.indexPathForRow(at: point) else { return }

        let devices = devicesRelay.value
        guard indexPath.row < devices.count else { return }

        let device = devices[indexPath.row]
        let isConnected = connectionStates.value[device.mUUID] == .paired
        self.dismiss()
        // 根据连接状态决定操作
        if isConnected {
            // 已连接设备：显示解除配对弹窗
            showUnpairAlert(for: device)
        } else {
            // 未连接设备：显示删除弹窗
            showDeleteAlert(for: device)
        }
    }

    /// 显示解除配对确认弹窗
    private func showUnpairAlert(for device: JL_EntityM) {
        let alertView = GlassesUnpairAlertView()
        alertView.setTitle(R.string.localizable.areYouSureYouWantToDisconnectTheGlassesFromYourPhone())
        alertView.onCancel = {
            JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 用户取消解除绑定")
        }
        alertView.onConfirm = { 
            JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 用户确认解除绑定: \(device.mUUID)")
            self.handleUnpairDevice(device)
        }
        alertView.show()
    }

    /// 显示删除设备确认弹窗
    private func showDeleteAlert(for device: JL_EntityM) {
        // 在闭包外捕获 onDeviceUnpaired 回调，避免 DeviceDropdownView 被释放后无法执行
        let deviceUnpairedCallback = self.onDeviceUnpaired

        let alertView = GlassesUnpairAlertView()
        alertView.setTitle(R.string.localizable.areYouSureYouWantToDeleteThisDevice())
        alertView.onCancel = {
            JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 用户取消删除设备")
        }
        alertView.onConfirm = {
            JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 用户确认删除设备: \(device.mUUID)")

            // 1. 从数据库删除设备
            DeviceDatabaseManager.shared.delete(uuid: device.mUUID)
            JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 已从数据库删除设备: \(device.mUUID)")

            // 2. 触发回调通知外部刷新 UI
            JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 触发 onDeviceUnpaired 回调")
            deviceUnpairedCallback?()

            // 3. 刷新列表
            self.refreshDeviceList()
        }
        alertView.show()
    }

    private func bindAddButton() {
        // 使用 RxSwift 处理添加按钮点击
        addDeviceButton.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.onAddDevice?()
                self?.dismiss()
            })
            .disposed(by: disposeBag)
    }

    private func bindConnectionState() {
        // 监听 BleManager 的连接状态变化
        BleManager.shared.connectionStateObservable
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] (uuid, status) in
                var states = self?.connectionStates.value ?? [:]
                states[uuid] = status
                self?.connectionStates.accept(states)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 公共方法

    /// 加载设备列表并显示
    func show(from sourceView: UIView, in parentView: UIView) {
        loadDeviceList()
        parentView.addSubview(self)

        self.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        parentView.layoutIfNeeded()

        // 计算弹出位置
        let sourceFrame = sourceView.convert(sourceView.bounds, to: parentView)
        let topOffset = sourceFrame.maxY - 18
        titleLabel.snp.updateConstraints { make in
            make.top.equalToSuperview().inset(topOffset)
        }
        parentView.layoutIfNeeded()

        // 动画展开
        UIView.animate(withDuration: animationDuration, delay: 0, options: .curveEaseOut) {
            self.backgroundMaskView.alpha = 1
            self.updateContainerHeight(animated: false)
            self.layoutIfNeeded()
        }
    }

    /// 收起下拉
    func dismiss() {
        
        UIView.animate(withDuration: animationDuration, delay: 0, options: .curveEaseIn) {
            self.backgroundMaskView.alpha = 0
            self.layoutIfNeeded()
        } completion: { _ in
            self.removeFromSuperview()
            self.onDismiss?()
        }
    }

    /// 设置当前活跃设备 UUID
    func setActiveDevice(uuid: String?) {
        activeDeviceUUID.accept(uuid)
    }

    /// 刷新设备列表
    func refreshDeviceList() {
        loadDeviceList()
    }

    // MARK: - 设备未连接提示

    /// 显示设备未连接提示
    // MARK: - 解除绑定处理

    /// 处理解除绑定设备（已连接设备）
    private func handleUnpairDevice(_ entity: JL_EntityM) {
        // 先收起下拉控件
        dismiss()
        performUnpair(entity)
    }

    /// 处理删除设备（未连接设备，仅从数据库删除）
    private func handleDeleteDevice(_ entity: JL_EntityM) {
        JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 开始删除未连接设备: \(entity.mUUID), 名称: \(entity.mItem)")

        // 未连接设备按拍板不弹「去系统设置忽略」提示，但仍需抑制系统回连，
        // 否则设备被系统持有时会被回连逻辑重新拉起
        UnpairCoordinator.shared.suppressOnly(uuid: entity.mUUID)

        // 从数据库中删除设备
        DeviceDatabaseManager.shared.delete(uuid: entity.mUUID)
        JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 从数据库删除设备: \(entity.mUUID)")

        // 刷新设备列表
        refreshDeviceList()

        // 触发解除绑定回调，通知外部刷新UI
        JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 触发 onDeviceUnpaired 回调")
        onDeviceUnpaired?()
        JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] onDeviceUnpaired 回调执行完成")
    }

    /// 执行解除绑定操作
    private func performUnpair(_ entity: JL_EntityM) {
        JLLogManager.logLevel(.DEBUG, content: "开始解除绑定设备: \(entity.mUUID), 名称: \(entity.mItem)")
        JLLogManager.logLevel(.DEBUG, content: "解除绑定前已连接设备数: \(BleManager.shared.connectedDevices.count)")

        // 统一交给 UnpairCoordinator：抑制回连 → 断开 → 删库 → 判定系统层持有 → 必要时提示
        // 下拉浮层本身就叠在眼镜主页上，无需返回主页，故不传 navigationController
        UnpairCoordinator.shared.perform(
            devices: [entity],
            deletingAll: false,
            extraUUIDs: [entity.mUUID],
            navigationController: nil
        )

        // 刷新列表并通知外部重置 UI
        refreshDeviceList()
        JLLogManager.logLevel(.DEBUG, content: "触发解除绑定回调，剩余设备: \(BleManager.shared.connectedDevices.map { $0.mItem })")
        onDeviceUnpaired?()
    }

    /// 查找当前视图所在的视图控制器
    private func findViewController() -> UIViewController? {
        var responder: UIResponder? = self
        while let nextResponder = responder?.next {
            if let viewController = nextResponder as? UIViewController {
                return viewController
            }
            responder = nextResponder
        }
        return nil
    }

    // MARK: - 私有方法

    private func loadDeviceList() {
        let savedDevices = DeviceDatabaseManager.shared.queryAll()
        let connectedDevices = BleManager.shared.connectedDevices
        let connectedUUIDs = Set(connectedDevices.map { $0.mUUID })
        let activeUUID = BleManager.shared.activeDeviceUUID
        let activeName = connectedDevices.first(where: { $0.mUUID == activeUUID })?.mPeripheral?.name ?? connectedDevices.first(where: { $0.mUUID == activeUUID })?.mItem ?? "无"

        JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 加载列表: 数据库\(savedDevices.count)台, 已连接\(connectedDevices.count)台, 活跃=\(activeName)")

        // 构建设备列表：已连接设备使用 connectedDevices 中的（有 mPeripheral），未连接设备使用 savedDevices 中的
        var allDevices: [JL_EntityM] = []

        // 首先添加活跃设备（如果有）
        if let activeUUID = activeUUID,
           let activeDevice = connectedDevices.first(where: { $0.mUUID == activeUUID }) {
            allDevices.append(activeDevice)
        }

        // 然后添加其他已连接的设备（排除活跃设备）
        for device in connectedDevices {
            if device.mUUID != activeUUID {
                allDevices.append(device)
            }
        }

        // 最后添加未连接的设备（从 savedDevices 中获取）
        for device in savedDevices {
            if !connectedUUIDs.contains(device.mUUID) {
                allDevices.append(device)
            }
        }

        // 打印排序后的设备名称列表
        let deviceNames = allDevices.map { $0.mPeripheral?.name ?? $0.mItem }.joined(separator: ", ")
        JLLogManager.logLevel(.DEBUG, content: "[DeviceDropdownView] 列表完成: 共\(allDevices.count)台 [\(deviceNames)]")

        devicesRelay.accept(allDevices)
        activeDeviceUUID.accept(activeUUID)

        // 初始化连接状态
        var states: [String: JL_EntityM_Status] = [:]
        for device in connectedDevices {
            states[device.mUUID] = .paired
        }
        connectionStates.accept(states)
    }

    private func updateContainerHeight(animated: Bool = true) {
        let count = devicesRelay.value.count
        let visibleCount = min(count, maxVisibleCells)
        let tableHeight = CGFloat(max(visibleCount, 1)) * cellHeight
        tableView.snp.updateConstraints { make in
            make.height.equalTo(tableHeight)
        }
        if animated {
            UIView.animate(withDuration: animationDuration) {
                self.layoutIfNeeded()
            }
        }
    }

    @objc private func backgroundTapped() {
        dismiss()
    }
}


// MARK: - DeviceDropdownCell

class DeviceDropdownCell: UITableViewCell {

    static let reuseIdentifier = "DeviceDropdownCell"

    // MARK: - 子视图

    private let containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 6
        view.layer.masksToBounds = true
        view.isUserInteractionEnabled = true
        return view
    }()

    /// 阴影层，用于实现外阴影效果
    private let shadowView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 6
        // 阴影配置：offset x:0, y:-1; blur:8; spread:0; color:#CDE6FB, alpha:0.2
        view.layer.shadowOffset = CGSize(width: 0, height: -1)
        view.layer.shadowRadius = 8
        view.layer.shadowColor = UIColor.eHex("#CDE6FB", alpha: 0.2).cgColor
        view.layer.shadowOpacity = 1.0
        return view
    }()

    private let deviceIconView: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.img_glasses_small()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    private let nameLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.9)
        return label
    }()
    
    private let connectionStateLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        label.textColor = .eHex("#1BC017")
        label.text = R.string.localizable.connected()
        label.isHidden = true
        label.textAlignment = .right
        return label
    }()

    private var entity: JL_EntityM?
    private var isConnected: Bool = false

    // MARK: - 初始化

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        backgroundColor = .clear
        selectionStyle = .none

        // 先添加阴影层，再添加容器视图（阴影在底层）
        contentView.addSubview(shadowView)
        contentView.addSubview(containerView)
        containerView.addSubview(deviceIconView)
        containerView.addSubview(nameLabel)
        containerView.addSubview(connectionStateLabel)

        // 阴影层和容器视图使用相同的约束
        shadowView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(8)
            make.left.right.equalToSuperview().inset(14)
        }

        containerView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(8)
            make.left.right.equalToSuperview().inset(14)
        }

        deviceIconView.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(12)
            make.centerY.equalToSuperview()
            make.width.equalTo(62)
            make.height.equalTo(23)
        }

        nameLabel.snp.makeConstraints { make in
            make.left.equalTo(deviceIconView.snp.right).offset(8)
            make.centerY.equalToSuperview()
            make.right.lessThanOrEqualTo(connectionStateLabel.snp.left).offset(-8)
        }

        connectionStateLabel.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(12)
            make.centerY.equalToSuperview()
            make.left.greaterThanOrEqualTo(nameLabel.snp.right).offset(8)
            make.width.lessThanOrEqualTo(100)
        }
    }

    // MARK: - 配置

    func configure(with device: JL_EntityM, isActive: Bool, connectionState: JL_EntityM_Status?) {
        // mItem 是只读属性，可能为空，使用 mPeripheral?.name 作为备选
        let displayName = device.mItem.isEmpty ? (device.mPeripheral?.name ?? "") : device.mItem
        nameLabel.text = displayName.isEmpty ? "Unknown Device" : displayName

        entity = device
        // 根据连接状态设置样式
        isConnected = connectionState == .paired

        if isConnected {
            // 已连接：显示"已连接"标签，绿色
            connectionStateLabel.isHidden = false
            connectionStateLabel.text = R.string.localizable.connected()
            connectionStateLabel.textColor = .eHex("#1BC017")
            containerView.layer.borderColor = UIColor.eHex("#3D9AFF").cgColor
            containerView.layer.borderWidth = 1
        } else {
            // 未连接：显示"未连接"标签，颜色 #000000 alpha 0.3
            connectionStateLabel.isHidden = false
            connectionStateLabel.text = R.string.localizable.disconnected()
            connectionStateLabel.textColor = .eHex("#000000", alpha: 0.3)
            containerView.layer.borderColor = UIColor.clear.cgColor
            containerView.layer.borderWidth = 0
        }

        // 活跃设备高亮显示，其他设备 dim
        if isActive {
            contentView.alpha = 1.0
            nameLabel.textColor = .eHex("#000000", alpha: 0.9)
            deviceIconView.alpha = 1.0
        } else {
            contentView.alpha = 1.0
            nameLabel.textColor = .eHex("#000000", alpha: 0.5)
            deviceIconView.alpha = 0.5
        }
    }

}
