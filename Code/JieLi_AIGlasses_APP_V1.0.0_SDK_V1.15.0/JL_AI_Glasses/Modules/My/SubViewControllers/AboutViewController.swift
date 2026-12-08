//
//  AboutViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/29.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RswiftResources
import RxSwift
import SnapKit
import Toast_Swift
import UIKit

class AboutViewController: BaseViewController {

    /// App图标
    private let appIconImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        imgv.image = R.image.about_img_88()
        imgv.layer.cornerRadius = 20
        imgv.layer.masksToBounds = true
        return imgv
    }()

    /// App名称
    private let appNameLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.jlaiGlasses()
        lab.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        lab.textColor = .eHex("#000000", alpha: 0.9)
        lab.textAlignment = .center
        return lab
    }()

    /// 版本号
    private let versionLab: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 14, weight: .regular)
        lab.textColor = .eHex("#999999", alpha: 1.0)
        lab.textAlignment = .center
        return lab
    }()

    /// 功能列表右侧约束（垂直条避让时动态更新）
    private var funcTableRightConstraint: Constraint?
    /// 最近一次应用的右侧避让宽度
    private var appliedTrailingAvoidance: CGFloat = -1

    /// 功能列表TableView
    private let funcTableView: UITableView = {
        let table = UITableView()
        table.backgroundColor = .white
        table.separatorStyle = .singleLine
        table.separatorColor = .eHex("#F0F0F0", alpha: 1.0)
        table.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)
        table.layer.cornerRadius = 10
        table.layer.masksToBounds = true
        table.isScrollEnabled = false
        table.rowHeight = 56
        return table
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 隐藏 TabBar
        tabBarController?.tabBar.isHidden = true
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        // 恢复 TabBar 显示
        tabBarController?.tabBar.isHidden = false
    }

    override func initUI() {
        super.initUI()

        // 设置导航栏标题
        navigationView.titleLab.text = R.string.localizable.about()

        // 设置版本号
        versionLab.text = getAppVersion()

        // 添加子视图
        view.addSubview(appIconImgv)
        view.addSubview(appNameLab)
        view.addSubview(versionLab)
        view.addSubview(funcTableView)

        // 设置约束
        setupConstraints()

        // 配置TableView
        funcTableView.delegate = self
        funcTableView.dataSource = self
        funcTableView.register(AboutFuncCell.self, forCellReuseIdentifier: "AboutFuncCell")
    }

    private func setupConstraints() {
        appIconImgv.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(40)
            make.centerX.equalToSuperview()
            make.width.height.equalTo(80)
        }

        appNameLab.snp.makeConstraints { make in
            make.top.equalTo(appIconImgv.snp.bottom).offset(16)
            make.left.right.equalToSuperview().inset(20)
        }

        versionLab.snp.makeConstraints { make in
            make.top.equalTo(appNameLab.snp.bottom).offset(8)
            make.left.right.equalToSuperview().inset(20)
        }

        funcTableView.snp.makeConstraints { make in
            make.top.equalTo(versionLab.snp.bottom).offset(40)
            make.left.equalToSuperview().inset(16)
            funcTableRightConstraint = make.right.equalToSuperview().inset(16).constraint
            make.height.equalTo(168) // 3行 * 56
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Duo 垂直条形态下，右侧预留区域会盖住 cell 的箭头图标，表格整体左移避让
        let avoidance = view.jl_verticalBarAvoidanceInsets()
        let inset = 16 + avoidance.right
        guard abs(inset - appliedTrailingAvoidance) > 0.5 else { return }
        appliedTrailingAvoidance = inset
        funcTableRightConstraint?.update(inset: inset)
    }

    /// 获取当前App版本号
    private func getAppVersion() -> String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        return R.string.localizable.version() + "V" + version
    }
}

// MARK: - UITableViewDelegate, UITableViewDataSource
extension AboutViewController: UITableViewDelegate, UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return 3
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "AboutFuncCell", for: indexPath) as! AboutFuncCell

        switch indexPath.row {
        case 0:
            cell.titleLab.text = R.string.localizable.userServiceAgreement()
        case 1:
            cell.titleLab.text = R.string.localizable.privacyPolicy()
        default:
            cell.titleLab.text = R.string.localizable.checkForUpdates()
        }

        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)

        switch indexPath.row {
        case 0:
            // 用户服务协议
            JLLogManager.logLevel(.DEBUG, content: "[AboutViewController] 点击用户服务协议")
            // TODO: 跳转到用户服务协议页面
        case 1:
            // 隐私政策
            JLLogManager.logLevel(.DEBUG, content: "[AboutViewController] 点击隐私政策")
            let vc = WebPolicyViewController(policyType: .privacyPolicy)
            vc.hidesBottomBarWhenPushed = true
            navigationController?.pushViewController(vc, animated: true)
        default:
            // 检测更新：暂无服务端接口，统一提示已是最新版本
            JLLogManager.logLevel(.DEBUG, content: "[AboutViewController] 点击检测更新")
            view.makeToast(R.string.localizable.alreadyLatestVersion(), position: .center)
        }
    }
}

// MARK: - AboutFuncCell
class AboutFuncCell: UITableViewCell {

    let titleLab: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 16, weight: .regular)
        lab.textColor = .eHex("#000000", alpha: 0.9)
        return lab
    }()

    private let arrowImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.image = UIImage(systemName: "chevron.right")
        imgv.tintColor = .eHex("#CCCCCC", alpha: 1.0)
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        backgroundColor = .white
        selectionStyle = .none

        contentView.addSubview(titleLab)
        contentView.addSubview(arrowImgv)

        titleLab.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(16)
            make.centerY.equalToSuperview()
        }

        arrowImgv.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-16)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(16)
        }
    }
}
