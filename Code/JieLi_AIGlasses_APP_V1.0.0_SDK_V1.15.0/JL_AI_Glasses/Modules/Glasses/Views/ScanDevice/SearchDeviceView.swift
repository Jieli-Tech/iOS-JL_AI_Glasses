//
//  SearchDeviceView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/15.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit
import JL_BLEKit

/// 搜索设备视图 - 整合搜索动画和设备列表
class SearchDeviceView: BaseView {

    // MARK: - 回调

    var onDeviceSelected: ((JL_EntityM) -> Void)?
    var onCancelTapped: (() -> Void)?
    var onManualPairTapped: (() -> Void)?
    var onStartPairingTapped: ((JL_EntityM) -> Void)?

    // MARK: - 子视图

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        label.textColor = .black
        label.textAlignment = .center
        label.text = R.string.localizable.searchingDevices()
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 14, weight: .regular)
        label.textColor = UIColor.eHex("#000000", alpha: 0.5)
        label.textAlignment = .center
        return label
    }()

    // 搜索动画 GIF
    private let gifImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .clear
        return imageView
    }()

    // 设备列表 TableView
    private let tableView: UITableView = {
        let table = UITableView()
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.rowHeight = 114
        table.layer.cornerRadius = 10
        table.isHidden = true
        table.register(DeviceCell.self, forCellReuseIdentifier: DeviceCell.reuseIdentifier)
        return table
    }()

    // 搜索状态底部区域（取消按钮 + 手动配对提示）
    private let searchingBottomContainer: UIView = {
        let view = UIView()
        view.backgroundColor = .clear
        return view
    }()

    private let cancelButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.setTitle(R.string.localizable.cancel(), for: .normal)
        btn.setTitleColor(.black, for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        btn.backgroundColor = UIColor.eHex("#F5F5F5")
        btn.layer.cornerRadius = 22
        return btn
    }()

    private let manualPairContainer: UIView = {
        let view = UIView()
        view.backgroundColor = .clear
        return view
    }()

    private let manualPairLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 14, weight: .regular)
        label.textColor = UIColor.eHex("#000000", alpha: 0.5)
        label.text = R.string.localizable.noDeviceFound()
        return label
    }()

    private let manualPairButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.setTitle(R.string.localizable.manualPair(), for: .normal)
        btn.setTitleColor(UIColor.eHex("#007AFF"), for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        return btn
    }()

    private let pairButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setTitle(R.string.localizable.startPairing(), for: .normal)
        btn.setTitleColor(.white, for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        btn.backgroundColor = UIColor.eHex("#007AFF")
        btn.layer.cornerRadius = 22
        return btn
    }()

    private let currentConnectView: DeviceItemView = {
        let view = DeviceItemView()
        view.isHidden = true
        view.isUserInteractionEnabled = false
        return view
    }()

    private let pairedFailedImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.icon_fail_88()
        imgv.isHidden = true
        imgv.isUserInteractionEnabled = false
        return imgv
    }()

    private lazy var closeButton: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_close_16(), for: .normal)
        btn.isHidden = true
        btn.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        return btn
    }()

    // MARK: - 属性

    private var devices: [JL_EntityM] = []
    private var selectedDevice: JL_EntityM?
    private var searchState: SearchState = .searching

    enum SearchState {
        case searching
        case deviceFound
        case pairing
        case paired
        case pairFailed
    }

    // MARK: - 初始化

    override func initUI() {
        super.initUI()
        setupUI()
        loadGifAnimation()
    }

    // MARK: - UI 设置

    private func setupUI() {
        backgroundColor = .white

        addSubview(titleLabel)
        addSubview(subtitleLabel)
        addSubview(gifImageView)
        addSubview(tableView)
        addSubview(searchingBottomContainer)
        addSubview(currentConnectView)
        addSubview(pairedFailedImgv)
        addSubview(pairButton)
        addSubview(closeButton)

        searchingBottomContainer.addSubview(cancelButton)
        searchingBottomContainer.addSubview(manualPairContainer)
        manualPairContainer.addSubview(manualPairLabel)
        manualPairContainer.addSubview(manualPairButton)


        // 标题
        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(20)
            make.centerX.equalToSuperview()
        }

        subtitleLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(8)
            make.centerX.equalToSuperview()
        }

        // GIF 动画视图
        gifImageView.snp.makeConstraints { make in
            make.top.equalTo(subtitleLabel.snp.bottom).offset(30)
            make.centerX.equalToSuperview()
            make.width.height.equalTo(200)
        }

        // 设备列表 TableView - 高度根据设备数量动态计算
        tableView.snp.makeConstraints { make in
            make.top.equalTo(subtitleLabel.snp.bottom).offset(20)
            make.left.right.equalToSuperview().inset(16)
            make.height.equalTo(120)
        }

        currentConnectView.snp.makeConstraints { make in
            make.top.equalTo(subtitleLabel.snp.bottom).offset(20)
            make.left.right.equalToSuperview().inset(16)
            make.height.equalTo(114)
        }

        pairedFailedImgv.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview()
            make.height.width.equalTo(88)
        }

        // 搜索状态底部容器 - 使用顶部约束定位，不固定到底部
        searchingBottomContainer.snp.makeConstraints { make in
            make.top.equalTo(gifImageView.snp.bottom).offset(30)
            make.left.right.equalToSuperview()
            make.height.equalTo(100)
        }

        cancelButton.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.left.right.equalToSuperview().inset(40)
            make.height.equalTo(44)
        }

        manualPairContainer.snp.makeConstraints { make in
            make.top.equalTo(cancelButton.snp.bottom).offset(16)
            make.centerX.equalToSuperview()
            make.height.equalTo(30)
        }

        manualPairLabel.snp.makeConstraints { make in
            make.left.centerY.equalToSuperview()
        }

        manualPairButton.snp.makeConstraints { make in
            make.left.equalTo(manualPairLabel.snp.right).offset(4)
            make.right.centerY.equalToSuperview()
        }

        // 关闭按钮（配对失败时显示，与 titleLabel 同行右侧）
        closeButton.snp.makeConstraints { make in
            make.centerY.equalTo(titleLabel)
            make.trailing.equalToSuperview().inset(20)
            make.width.height.equalTo(16)
        }

        // 设备列表状态底部容器
        pairButton.snp.makeConstraints { make in
            make.top.equalTo(tableView.snp.bottom).offset(50)
            make.left.right.equalToSuperview().inset(20)
            make.height.equalTo(44)
        }

        // 事件绑定
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)
        pairButton.addTarget(self, action: #selector(pairTapped), for: .touchUpInside)
        manualPairButton.addTarget(self, action: #selector(manualPairTapped), for: .touchUpInside)

        // TableView 代理
        tableView.delegate = self
        tableView.dataSource = self
    }

    /// 加载 GIF 动画
    private func loadGifAnimation() {
        guard let gifPath = Bundle.main.path(forResource: "search", ofType: "gif"),
              let gifData = try? Data(contentsOf: URL(fileURLWithPath: gifPath)) else {
            print("[SearchDeviceView] Failed to load search.gif")
            return
        }

        // 使用 UIImage 的 animatedImage 方式加载 GIF
        if let source = CGImageSourceCreateWithData(gifData as CFData, nil) {
            let count = CGImageSourceGetCount(source)
            var images: [UIImage] = []
            var duration: TimeInterval = 0

            for i in 0..<count {
                if let cgImage = CGImageSourceCreateImageAtIndex(source, i, nil) {
                    let image = UIImage(cgImage: cgImage)
                    images.append(image)

                    // 获取帧延迟时间
                    if let properties = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [String: Any],
                       let gifProperties = properties[kCGImagePropertyGIFDictionary as String] as? [String: Any],
                       let delayTime = gifProperties[kCGImagePropertyGIFDelayTime as String] as? TimeInterval {
                        duration += delayTime
                    } else {
                        duration += 0.1 // 默认 0.1 秒
                    }
                }
            }

            if !images.isEmpty {
                gifImageView.image = UIImage.animatedImage(with: images, duration: duration)
                gifImageView.startAnimating()
            }
        }
    }

    // MARK: - 公共方法

    /// 开始搜索动画
    func startSearching() {
        searchState = .searching
        devices = []
        selectedDevice = nil
        updatePairButtonState()
        updateUI()
        gifImageView.startAnimating()
    }

    /// 显示搜索到的设备列表
    func showDevices(_ devices: [JL_EntityM]) {
        self.devices = devices
        self.selectedDevice = nil
        self.searchState = .deviceFound
        self.selectedDevice = devices.first
        gifImageView.stopAnimating()
        updatePairButtonState()
        updateUI()
        tableView.reloadData()
//        // 更新 TableView 高度
//        let height = min(CGFloat(devices.count) * 100, 300)
//        tableView.snp.updateConstraints { make in
//            make.height.equalTo(height)
//        }
    }

    /// 更新配对状态
    func updatePairState(_ state: SearchState, _ currentDevice: JL_EntityM) {
        searchState = state
        selectedDevice = currentDevice
        updateUI()
    }

    /// 停止搜索
    func stopSearching() {
        gifImageView.stopAnimating()
    }

    /// 显示手动配对选项
    func showManualPairOption() {
        manualPairContainer.isHidden = false
        manualPairContainer.alpha = 1.0
    }

    // MARK: - 私有方法

    private func updateUI() {
        switch searchState {
        case .searching:
            subtitleLabel.isHidden = false
            gifImageView.isHidden = false
            tableView.isHidden = true
            currentConnectView.isHidden = true
            pairedFailedImgv.isHidden = true
            closeButton.isHidden = true
            titleLabel.text = R.string.localizable.searchingDevices()

            searchingBottomContainer.isHidden = false
            pairButton.isHidden = true

        case .deviceFound:
            subtitleLabel.text = R.string.localizable.pleaseSelectGlassesToPair()
            subtitleLabel.isHidden = false

            gifImageView.isHidden = true
            tableView.isHidden = false
            currentConnectView.isHidden = true
            pairedFailedImgv.isHidden = true
            closeButton.isHidden = true

            selectedDevice = nil
            updatePairButtonState()
            pairButton.setTitle(R.string.localizable.startPairing(), for: .normal)
            searchingBottomContainer.isHidden = true
            pairButton.isHidden = false

        case .pairing:
            tableView.isHidden = true
            gifImageView.isHidden = true
            searchingBottomContainer.isHidden = true
            currentConnectView.isHidden = false
            pairedFailedImgv.isHidden = true
            closeButton.isHidden = true
            titleLabel.text = R.string.localizable.pairing()
            updatePairButtonState()
            pairButton.isHidden = false
            if let device = selectedDevice {
                currentConnectView.configure(with: device, isSelected: true)
            }
            subtitleLabel.isHidden = true

        case .pairFailed:
            tableView.isHidden = true
            gifImageView.isHidden = true
            searchingBottomContainer.isHidden = true
            currentConnectView.isHidden = true
            pairedFailedImgv.isHidden = false
            closeButton.isHidden = false
            updatePairButtonState()
            titleLabel.text = R.string.localizable.pairFailed()
            pairButton.setTitle(R.string.localizable.retry(), for: .normal)
            pairButton.backgroundColor = .eHex("#F6F7F8")
            pairButton.isUserInteractionEnabled = true
            pairButton.setTitleColor(.eHex("#000000", alpha: 0.9), for: .normal)
            pairButton.isHidden = false
            pairButton.alpha = 1.0
            subtitleLabel.isHidden = true

        case .paired:
            tableView.isHidden = true
            gifImageView.isHidden = true
            searchingBottomContainer.isHidden = true
            pairButton.isHidden = false
            currentConnectView.isHidden = false
            pairedFailedImgv.isHidden = true
            closeButton.isHidden = true
            titleLabel.text = R.string.localizable.paired()
            if let device = selectedDevice {
                currentConnectView.configure(with: device, isSelected: true)
            }
            pairButton.setTitle(R.string.localizable.done(), for: .normal)
            pairButton.isUserInteractionEnabled = true
            pairButton.alpha = 1.0
            pairButton.backgroundColor = .eHex("#3D9AFF")
            pairButton.setTitleColor(.white, for: .normal)
            subtitleLabel.isHidden = true
        }


        setNeedsLayout()
        layoutIfNeeded()
    }

    private func updatePairButtonState() {
        pairButton.isUserInteractionEnabled = selectedDevice == nil
        pairButton.alpha = selectedDevice != nil ? 0.38 : 1
        pairButton.backgroundColor = .eHex("#3D9AFF")
        pairButton.setTitle(R.string.localizable.startPairing(), for: .normal)
        pairButton.setTitleColor(.white, for: .normal)
    }

    // MARK: - 事件处理

    @objc private func cancelTapped() {
        onCancelTapped?()
    }

    @objc private func pairTapped() {
        if searchState == .paired {
            onCancelTapped?()
            return
        }
        guard let device = selectedDevice ?? devices.first else { return }
        onStartPairingTapped?(device)
    }

    @objc private func manualPairTapped() {
        onManualPairTapped?()
    }

    @objc private func closeTapped() {
        onCancelTapped?()
    }
}

// MARK: - UITableViewDelegate, UITableViewDataSource

extension SearchDeviceView: UITableViewDelegate, UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return devices.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: DeviceCell.reuseIdentifier, for: indexPath) as? DeviceCell else {
            return UITableViewCell()
        }

        let device = devices[indexPath.row]
        let isSelected = selectedDevice?.mUUID == device.mUUID
        cell.configure(with: device, isSelected: isSelected)

        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let device = devices[indexPath.row]
        selectedDevice = device
        updatePairButtonState()
        tableView.reloadData()
        // 立即触发配对流程，确保流畅切换
        onDeviceSelected?(device)
    }
    
    /// 切换到配对状态，确保 UI 立即更新
    func transitionToPairingState(_ device: JL_EntityM) {
        // 隐藏设备列表相关视图
        tableView.isHidden = true
        gifImageView.isHidden = true
        searchingBottomContainer.isHidden = true
        
        // 显示配对状态视图
        searchState = .pairing
        selectedDevice = device
        updateUI()
        
        // 强制立即布局，避免闪烁
        setNeedsLayout()
        layoutIfNeeded()
    }
}

// MARK: - DeviceCell

class DeviceCell: UITableViewCell {

    static let reuseIdentifier = "DeviceCell"

    private let containerView: DeviceItemView = {
        let view = DeviceItemView()
        return view
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        backgroundColor = .clear
        selectionStyle = .none

        contentView.addSubview(containerView)

        containerView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

    }

    func configure(with device: JL_EntityM, isSelected: Bool) {
        containerView.configure(with: device, isSelected: isSelected)
    }
}

//MARK: - DeviceItemView
class DeviceItemView: BaseView {
    let containerView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.eHex("#F7F8F9")
        view.layer.cornerRadius = 10
        return view
    }()

    let deviceImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    let nameLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.9)
        return label
    }()

    override func initUI() {
        super.initUI()

        addSubview(containerView)
        containerView.addSubview(deviceImageView)
        containerView.addSubview(nameLabel)

        containerView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        deviceImageView.snp.makeConstraints { make in
            make.top.equalToSuperview().inset(20)
            make.width.equalTo(98)
            make.height.equalTo(35)
            make.centerX.equalToSuperview()
        }

        nameLabel.snp.makeConstraints { make in
            make.top.equalTo(deviceImageView.snp.bottom).offset(14)
            make.centerX.equalToSuperview()
        }
    }

    func configure(with device: JL_EntityM, isSelected: Bool) {
        deviceImageView.image = R.image.img_glasses_small()
        nameLabel.text = BleManager.displayName(for: device)
    }
}
