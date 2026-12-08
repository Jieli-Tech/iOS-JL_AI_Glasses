//
//  ScheduleReminderViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/1.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RxSwift
import RxCocoa
import RswiftResources
import Toast_Swift
import JLLogHelper

/// 日程提醒详情页面
/// 过滤栏（全部/计划中/已过期）+ 日程列表（左滑删除）+ 空状态 + 添加浮窗
final class ScheduleReminderViewController: BaseViewController {

    private let viewModel = ScheduleViewModel.shared

    // MARK: - UI

    /// 过滤栏
    private let filterTabBar = SegmentTabBar()

    /// 日程列表
    private lazy var tableView: UITableView = {
        let tv = UITableView(frame: .zero, style: .plain)
        tv.backgroundColor = .clear
        tv.separatorStyle = .none
        tv.rowHeight = ScheduleSwipeCell.containerHeight + ScheduleSwipeCell.cellSpacing
        tv.dataSource = self
        tv.delegate = self
        tv.register(ScheduleSwipeCell.self, forCellReuseIdentifier: ScheduleSwipeCell.reuseIdentifier)
        tv.showsVerticalScrollIndicator = false
        return tv
    }()

    /// 空状态视图
    private let emptyView = UIView()
    private let emptyImageView = UIImageView()
    private let emptyTitleLabel = UILabel()
    private let emptyHintLabel = UILabel()

    /// 右下角添加浮窗（当前仅占位，点击提示通过眼镜语音添加）
    private let addButton = UIButton(type: .custom)

    /// 当前展示的日程列表
    private var displayItems: [ScheduleItem] = []

    // MARK: - 生命周期

    override func initUI() {
        super.initUI()
        navigationView.title = R.string.localizable.schedule()
        navigationView.bgColor = .eHex("#FFFFFF")

        view.addSubview(filterTabBar)
        view.addSubview(tableView)
        view.addSubview(emptyView)
        view.addSubview(addButton)
        setupEmptyView()
        stepUILayout()
    }

    override func initData() {
        super.initData()
        viewModel.reloadFromDatabase()
        filterTabBar.setTitles(ScheduleFilter.allCases.map { $0.title })

        // 过滤栏切换 → VM
        filterTabBar.selectedIndex
            .observe(on: MainScheduler.instance)
            .map { ScheduleFilter(rawValue: $0) ?? .all }
            .distinctUntilChanged()
            .subscribe(onNext: { [weak self] filter in
                ScheduleSwipeCell.closeOpenCell()
                self?.viewModel.applyFilter(filter)
            })
            .disposed(by: disposeBag)

        // VM → 列表刷新
        viewModel.filteredItems
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] items in
                guard let self = self else { return }
                self.displayItems = items
                self.tableView.reloadData()
                self.emptyView.isHidden = !items.isEmpty
            })
            .disposed(by: disposeBag)

        addButton.rx.tap
            .subscribe(onNext: { [weak self] _ in
                JLLogManager.logLevel(.DEBUG, content: "[ScheduleVC] 点击添加日程按钮")
                let vc = ScheduleCreateViewController()
                vc.onScheduleCreated = { [weak self] item in
                    guard let self = self else { return }
                    self.viewModel.add(item: item)
                    self.filterTabBar.selectedIndex.accept(ScheduleFilter.all.rawValue)
                }
                self?.navigationController?.pushViewController(vc, animated: true)
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 布局

    private func stepUILayout() {
        filterTabBar.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(16)
            make.top.equalTo(navigationView.snp.bottom).offset(24)
            make.height.equalTo(32)
        }
        tableView.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(12)
            make.top.equalTo(filterTabBar.snp.bottom).offset(20)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom)
        }
        emptyView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(filterTabBar.snp.bottom).offset(60)
            make.left.right.equalToSuperview()
        }
        addButton.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(16)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).inset(34)
            make.size.equalTo(CGSize(width: 54, height: 54))
        }
    }

    private func setupEmptyView() {
        emptyView.backgroundColor = .clear
        emptyView.isHidden = true

        emptyImageView.image = R.image.photo_img_box()
        emptyImageView.contentMode = .scaleAspectFit

        emptyTitleLabel.text = R.string.localizable.noScheduleToday()
        emptyTitleLabel.textColor = .eHex("#000000", alpha: 0.7)
        emptyTitleLabel.font = UIFont(name: "PingFangSC-Medium", size: 14) ?? .systemFont(ofSize: 14, weight: .medium)
        emptyTitleLabel.textAlignment = .center

        emptyHintLabel.text = R.string.localizable.trySayingToYourGlasses()
            + "\n"
            + R.string.localizable.xiaojieAddAWorkoutReminderAt3PM()
        emptyHintLabel.textColor = .eHex("#000000", alpha: 0.4)
        emptyHintLabel.font = UIFont(name: "PingFangSC-Medium", size: 12) ?? .systemFont(ofSize: 12, weight: .medium)
        emptyHintLabel.textAlignment = .center
        emptyHintLabel.numberOfLines = 0

        emptyView.addSubview(emptyImageView)
        emptyView.addSubview(emptyTitleLabel)
        emptyView.addSubview(emptyHintLabel)

        emptyImageView.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalToSuperview()
            make.size.equalTo(CGSize(width: 178, height: 178))
        }
        emptyTitleLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(emptyImageView.snp.bottom)
        }
        emptyHintLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.equalTo(emptyTitleLabel.snp.bottom).offset(3)
            make.bottom.equalToSuperview()
        }

        addButton.setBackgroundImage(R.image.schedule_icon_add(), for: .normal)
    }
}

// MARK: - UITableViewDataSource

extension ScheduleReminderViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        displayItems.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(withIdentifier: ScheduleSwipeCell.reuseIdentifier, for: indexPath) as? ScheduleSwipeCell else {
            return UITableViewCell()
        }
        let item = displayItems[indexPath.row]
        cell.configure(with: item)
        cell.onDeleteTapped = { [weak self] in
            self?.viewModel.deleteItem(id: item.id)
        }
        return cell
    }
}

// MARK: - UITableViewDelegate

extension ScheduleReminderViewController: UITableViewDelegate {

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        ScheduleSwipeCell.closeOpenCell()
    }
}
