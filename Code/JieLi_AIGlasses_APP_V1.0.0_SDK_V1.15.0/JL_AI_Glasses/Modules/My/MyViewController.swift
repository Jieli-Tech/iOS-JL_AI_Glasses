//
//  MyViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import RswiftResources
import UIKit
import RxSwift
import SnapKit
import RxRelay
import RxCocoa
import Kingfisher

class MyViewController: BaseViewController {

    // MARK: Background

    private let bgImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFill
        imgv.image = R.image.mine_img_bg()
        return imgv
    }()

    // MARK: User Profile

    private let profileHeaderView = UserProfileHeaderView()

    // MARK: Menu Table

    private let subFuncTable: UITableView = {
        let table = UITableView()
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.register(SubFuncTableCell.self, forCellReuseIdentifier: "SubFuncTableCell")
        table.tableFooterView = UIView()
        table.rowHeight = 56
        table.layer.cornerRadius = 8
        table.layer.masksToBounds = true
        table.isScrollEnabled = false
        return table
    }()

    private var funcModels: BehaviorRelay<[SubFuncTableCell.SubFuncModel]> = .init(value: [])

    override func initUI() {
        super.initUI()
        navigationView.isHidden = true
        view.addSubview(bgImgv)
        view.addSubview(profileHeaderView)
        view.addSubview(subFuncTable)
        setUpLayout()
        bindAction()
    }

    private func setUpLayout() {
        bgImgv.snp.makeConstraints { make in
            make.top.left.right.equalToSuperview()
        }

        profileHeaderView.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(66)
            make.left.right.equalToSuperview()
            make.height.equalTo(66)
        }

        subFuncTable.snp.makeConstraints { make in
            make.top.equalTo(profileHeaderView.snp.bottom).offset(20)
            make.left.right.equalToSuperview().inset(16)
            make.height.equalTo(funcModels.value.count * 56)
        }
    }

    private func bindAction() {
        // Table data binding
        funcModels.bind(
            to: subFuncTable.rx.items(
                cellIdentifier: "SubFuncTableCell",
                cellType: SubFuncTableCell.self
            )
        ) { index, model, cell in
            cell.bind(model: model)
        }.disposed(by: disposeBag)

        // Table selection
        subFuncTable.rx.itemSelected
            .subscribe(onNext: { [weak self] index in
                guard let self = self else { return }
                switch index.row {
                case 0:
                    let vc = AccountSafetyViewController()
                    vc.hidesBottomBarWhenPushed = true
                    self.navigationController?.pushViewController(vc, animated: true)
                case 1:
                    let vc = ExperienceImprovementViewController()
                    vc.hidesBottomBarWhenPushed = true
                    self.navigationController?.pushViewController(vc, animated: true)
                case 2:
                    let vc = FeedbackViewController()
                    vc.hidesBottomBarWhenPushed = true
                    self.navigationController?.pushViewController(vc, animated: true)
                case 3:
                    let vc = AboutViewController()
                    vc.hidesBottomBarWhenPushed = true
                    self.navigationController?.pushViewController(vc, animated: true)
                default:
                    break
                }
                subFuncTable.deselectRow(at: index, animated: true)
            }).disposed(by: disposeBag)

        // Profile tap
        profileHeaderView.onTap = { [weak self] in
            self?.profileTapped()
        }
    }

    // MARK: Profile tap

    @objc private func profileTapped() {
        let vc = EditUserInfoViewController()
        vc.onProfileUpdated = { [weak self] in
            self?.fetchUserInfo()
        }
        vc.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(vc, animated: true)
    }

    // MARK: User Info

    private func fetchUserInfo() {
        UserService.shared.getUserInfo { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let info):
                let display = UserDatabaseManager.shared.query() ?? info
                let localAvatar = UserDatabaseManager.shared.localAvatarImage(userId: info.id)
                self.profileHeaderView.nickname = display.username
                self.profileHeaderView.phone = display.mobile ?? ""
                self.profileHeaderView.setAvatar(
                    localImage: localAvatar,
                    url: display.avatar,
                    placeholder: R.image.picture_default()
                )
            case .failure:
                break
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        fetchUserInfo()
    }

    override func initData() {
        super.initData()
        funcModels.accept(
            [
                SubFuncTableCell.SubFuncModel(
                    name: R.string.localizable.accountSecurity(),
                    image: R.image.mine_icon_account()
                ),
                SubFuncTableCell.SubFuncModel(
                    name: R.string.localizable.experienceImprovementPlan(),
                    image: R.image.mine_icon_plan()
                ),
                SubFuncTableCell.SubFuncModel(
                    name: R.string.localizable.feedback(),
                    image: R.image.mine_icon_feedback()
                ),
                SubFuncTableCell.SubFuncModel(
                    name: R.string.localizable.about(),
                    image: R.image.mine_icon_about()
                )
            ]
        )
    }
}
