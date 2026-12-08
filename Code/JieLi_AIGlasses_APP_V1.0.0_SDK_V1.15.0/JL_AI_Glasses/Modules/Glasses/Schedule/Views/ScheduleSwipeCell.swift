//
//  ScheduleSwipeCell.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/9/1.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources

/// 日程列表滑动删除 Cell
/// 左滑露出删除按钮（#FC5353，右侧圆角 8），点击删除回调给外部处理
final class ScheduleSwipeCell: UITableViewCell {

    static let reuseIdentifier = "ScheduleSwipeCell"
    /// 删除按钮宽度
    static let deleteButtonWidth: CGFloat = 68
    /// 内容容器高度（设计稿 Cell 高）
    static let containerHeight: CGFloat = 80
    /// Cell 之间间距（设计稿 margin-bottom 10）
    static let cellSpacing: CGFloat = 10

    /// 点击删除按钮回调
    var onDeleteTapped: (() -> Void)?

    // MARK: - UI

    /// 白色圆角容器（随滑动左移露出底层删除按钮）
    private let containerView = UIView()
    private let titleLabel = UILabel()
    private let timeLabel = UILabel()

    /// 删除按钮
    private let deleteControl = UIControl()
    private let deleteIconView = UIImageView()
    private let deleteLabel = UILabel()

    /// 容器左偏移约束（负值表示已滑开）
    private var containerLeading: Constraint?
    /// 当前左偏移
    private var containerOffset: CGFloat = 0

    /// 当前全局已滑开的 Cell（同一时间只允许一个滑开）
    private static weak var openCell: ScheduleSwipeCell?

    // MARK: - 初始化

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        if Self.openCell === self {
            Self.openCell = nil
        }
        updateContainer(offset: 0, animated: false)
    }

    // MARK: - UI 构建

    private func setupUI() {
        selectionStyle = .none
        backgroundColor = .clear
        contentView.backgroundColor = .clear
        contentView.clipsToBounds = true

        // 底层删除按钮
        deleteControl.backgroundColor = .eHex("#FC5353")
        deleteControl.layer.cornerRadius = 8
        deleteControl.layer.maskedCorners = [.layerMaxXMinYCorner, .layerMaxXMaxYCorner]
        deleteControl.layer.masksToBounds = true
        deleteControl.addTarget(self, action: #selector(deleteControlTapped), for: .touchUpInside)
        contentView.addSubview(deleteControl)

        deleteIconView.image = R.image.file_icon_delete_dis()
        deleteIconView.contentMode = .scaleAspectFit

        deleteLabel.text = R.string.localizable.delete()
        deleteLabel.textColor = .eHex("#FFFFFF")
        deleteLabel.font = UIFont(name: "PingFangSC-Regular", size: 14) ?? .systemFont(ofSize: 14)
        deleteLabel.textAlignment = .center

        let deleteStack = UIStackView(arrangedSubviews: [deleteIconView, deleteLabel])
        deleteStack.axis = .vertical
        deleteStack.alignment = .center
        deleteStack.spacing = 4
        // 让 UIControl 本身接收点击，避免 UIStackView 拦截触摸
        deleteStack.isUserInteractionEnabled = false
        deleteIconView.isUserInteractionEnabled = false
        deleteLabel.isUserInteractionEnabled = false
        deleteControl.addSubview(deleteStack)

        // 白色圆角内容容器
        containerView.backgroundColor = .eHex("#FFFFFF")
        containerView.layer.cornerRadius = 8
        containerView.layer.masksToBounds = true
        contentView.addSubview(containerView)

        titleLabel.textColor = .eHex("#242424")
        titleLabel.font = UIFont(name: "PingFangSC-Medium", size: 17) ?? .systemFont(ofSize: 17, weight: .medium)

        timeLabel.textColor = .eHex("#000000", alpha: 0.6)
        timeLabel.font = UIFont(name: "PingFangSC-Regular", size: 11) ?? .systemFont(ofSize: 11)

        containerView.addSubview(titleLabel)
        containerView.addSubview(timeLabel)

        deleteControl.snp.makeConstraints { make in
            make.top.right.equalToSuperview()
            make.width.equalTo(Self.deleteButtonWidth)
            make.height.equalTo(Self.containerHeight)
        }
        deleteIconView.snp.makeConstraints { make in
            make.size.equalTo(CGSize(width: 16, height: 16))
        }
        deleteStack.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }
        containerView.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.width.equalToSuperview()
            make.height.equalTo(Self.containerHeight)
            containerLeading = make.leading.equalToSuperview().offset(0).constraint
        }
        titleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(12)
            make.top.equalToSuperview().inset(17)
            make.right.lessThanOrEqualToSuperview().inset(12)
        }
        timeLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().inset(12)
            make.top.equalTo(titleLabel.snp.bottom).offset(6)
            make.right.lessThanOrEqualToSuperview().inset(12)
        }

        // 水平滑动展开/收起
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        containerView.addGestureRecognizer(pan)
    }

    // MARK: - 数据配置

    /// 填充日程数据，过期日程内容淡显
    func configure(with item: ScheduleItem) {
        titleLabel.text = item.title
        timeLabel.text = DateFormatter.scheduleTime.string(from: item.timestamp)
        let alpha: CGFloat = item.isExpired ? 0.4 : 1.0
        titleLabel.alpha = alpha
        timeLabel.alpha = alpha
    }

    // MARK: - 状态管理

    /// 关闭当前已滑开的 Cell（列表滚动、其他 Cell 滑动时调用）
    static func closeOpenCell() {
        openCell?.updateContainer(offset: 0, animated: true)
        openCell = nil
    }

    private func updateContainer(offset: CGFloat, animated: Bool) {
        containerOffset = offset
        containerLeading?.update(offset: offset)
        guard animated else {
            contentView.layoutIfNeeded()
            return
        }
        UIView.animate(withDuration: 0.25, animations: { [weak self] in
            guard let self = self else { return }
            self.contentView.layoutIfNeeded()
        })
    }

    // MARK: - 事件

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            Self.closeOpenCell()
        case .changed:
            let translation = gesture.translation(in: contentView).x
            gesture.setTranslation(.zero, in: contentView)
            let offset = min(0, max(-Self.deleteButtonWidth, containerOffset + translation))
            updateContainer(offset: offset, animated: false)
        case .ended, .cancelled:
            let shouldOpen = containerOffset < -Self.deleteButtonWidth / 2
            let target: CGFloat = shouldOpen ? -Self.deleteButtonWidth : 0
            updateContainer(offset: target, animated: true)
            Self.openCell = shouldOpen ? self : nil
        default:
            break
        }
    }

    @objc private func deleteControlTapped() {
        updateContainer(offset: 0, animated: true)
        Self.openCell = nil
        onDeleteTapped?()
    }

    // MARK: - UIGestureRecognizerDelegate

    /// 仅水平方向位移明显时才触发滑动，避免与 tableView 纵向滚动冲突
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let velocity = pan.velocity(in: contentView)
        return abs(velocity.x) > abs(velocity.y)
    }
}
