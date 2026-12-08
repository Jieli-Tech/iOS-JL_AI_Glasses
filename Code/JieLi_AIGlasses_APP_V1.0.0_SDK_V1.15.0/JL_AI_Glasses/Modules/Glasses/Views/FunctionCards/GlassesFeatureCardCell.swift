//
//  GlassesFeatureCardCell.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RxSwift
import SnapKit
import RswiftResources

/// 功能卡片 Cell（统一风格：标题在左，图标在右，48×48，无背景无圆角）
final class GlassesFeatureCardCell: UICollectionViewCell {

    // MARK: - 属性

    var cellDisposeBag = DisposeBag()
    var cardItem: FeatureCardItem?

    var isInteractionDisabled: Bool = false {
        didSet { updateInteractionState() }
    }

    // MARK: - 子视图

    /// 白色圆角卡片背景
    private lazy var containerView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        view.layer.cornerRadius = 8
        view.layer.masksToBounds = true
        return view
    }()

    /// 标题标签（左）
    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 15)
        label.textColor = UIColor.eHex("#000000", alpha: 0.9)
        label.textAlignment = .left
        return label
    }()

    /// 图标视图（右，48×48，无背景无圆角）
    private lazy var iconImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    // MARK: - 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(containerView)
        containerView.addSubview(titleLabel)
        containerView.addSubview(iconImageView)

        containerView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        titleLabel.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(16)
            make.centerY.equalToSuperview()
        }

        iconImageView.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-16)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(48)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - 配置

    func configure(with item: FeatureCardItem) {
        cardItem = item
        titleLabel.text = item.title
        iconImageView.image = UIImage(named: item.icon.name, in: item.icon.bundle, compatibleWith: nil)
    }

    func bindCardState(viewModel: GlassesFeatureCardViewModel) {
        viewModel.activeFunction
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] activeFunc in
                let isActive = (activeFunc != nil && activeFunc != .camera)
                self?.isInteractionDisabled = isActive
            })
            .disposed(by: cellDisposeBag)
    }

    private func updateInteractionState() {
        contentView.alpha = isInteractionDisabled ? 0.4 : 1.0
        isUserInteractionEnabled = !isInteractionDisabled
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        cellDisposeBag = DisposeBag()
        cardItem = nil
        isInteractionDisabled = false
        contentView.alpha = 1.0
        isUserInteractionEnabled = true
    }
}
