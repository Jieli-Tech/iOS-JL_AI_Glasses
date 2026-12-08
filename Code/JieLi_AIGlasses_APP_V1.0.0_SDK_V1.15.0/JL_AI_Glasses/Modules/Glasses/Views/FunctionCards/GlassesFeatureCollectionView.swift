//
//  GlassesFeatureCollectionView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/13.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RxSwift
import RxCocoa
import SnapKit

/// 功能卡片 CollectionView 容器
/// 每个 cell 宽度为屏幕宽度的 50%，内容区与录音卡片左右对齐
final class GlassesFeatureCollectionView: BaseView {

    // MARK: - 回调

    /// 相机卡片点击回调
    var onCameraTapped: (() -> Void)?

    /// 翻译交流卡片点击回调
    var onTranslateTapped: (() -> Void)?
    var onGestureTapped: (() -> Void)?

    /// 日程提醒卡片点击回调
    var onScheduleTapped: (() -> Void)?

    // MARK: - 常量

    private let interitemSpacing: CGFloat = 11
    private let lineSpacing: CGFloat = 10
    private let cellHeight: CGFloat = 64
    private let reuseIdentifier = "FeatureCardCell"

    // MARK: - 属性

    private var viewModel: GlassesFeatureCardViewModel?
    private var cardItems: [FeatureCardItem] = []

    // MARK: - CollectionView

    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumInteritemSpacing = interitemSpacing
        layout.minimumLineSpacing = lineSpacing
        layout.sectionInset = .zero

        let cv = UICollectionView(frame: .zero, collectionViewLayout: layout)
        cv.backgroundColor = .clear
        cv.isScrollEnabled = false
        cv.delegate = self
        cv.dataSource = self
        cv.register(GlassesFeatureCardCell.self, forCellWithReuseIdentifier: reuseIdentifier)
        return cv
    }()

    // MARK: - 初始化

    override func initUI() {
        super.initUI()
        addSubview(collectionView)
        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview().priority(999)
        }
    }

    // MARK: - 绑定 ViewModel

    func bindViewModel(_ viewModel: GlassesFeatureCardViewModel) {
        self.viewModel = viewModel

        viewModel.featureCardItems
            .distinctUntilChanged()
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] items in
                self?.cardItems = items
                self?.collectionView.reloadData()
                self?.updateCollectionViewHeight()
            })
            .disposed(by: disposeBag)
    }

    // MARK: - 高度计算

    private func updateCollectionViewHeight() {
        let rows = ceil(Double(cardItems.count) / 2.0)
        let totalHeight = rows * Double(cellHeight + lineSpacing) - Double(lineSpacing)

        collectionView.snp.remakeConstraints { make in
            make.edges.equalToSuperview().priority(999)
            make.height.equalTo(max(totalHeight, 0)).priority(999)
        }

        superview?.setNeedsLayout()
        superview?.layoutIfNeeded()
    }
}

// MARK: - UICollectionViewDataSource

extension GlassesFeatureCollectionView: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return cardItems.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let item = cardItems[indexPath.item]
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: reuseIdentifier,
            for: indexPath
        ) as? GlassesFeatureCardCell else {
            return UICollectionViewCell()
        }

        cell.configure(with: item)
        if let vm = viewModel {
            cell.bindCardState(viewModel: vm)
        }
        return cell
    }
}

// MARK: - UICollectionViewDelegateFlowLayout

extension GlassesFeatureCollectionView: UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let width = (collectionView.bounds.width - interitemSpacing) / 2.0
        return CGSize(width: width, height: cellHeight)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let item = cardItems[indexPath.item]
        // 相机激活时也允许再次点击进入设置页；
        // 其他活跃功能（如录音）则阻止所有卡片点击
        let active = viewModel?.activeFunction.value
        let blocked = (active != nil && active != .camera)
        guard !blocked else { return }

        switch item.cardType {
        case .camera:
            viewModel?.activateFeature(.camera)
            onCameraTapped?()
        case .gesture:
            onGestureTapped?()
        case .voiceAssistant, .stepCount:
            break
        case .schedule:
            onScheduleTapped?()
        case .translate:
            viewModel?.activateFeature(.translate)
            onTranslateTapped?()
        }
    }
}
