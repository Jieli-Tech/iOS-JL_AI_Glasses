//
//  EQModeCollectionView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/6/3.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RswiftResources
import SnapKit

/// EQ 模式选择回调
protocol EQModeCollectionViewDelegate: AnyObject {
    func eqModeCollectionView(_ collectionView: EQModeCollectionView, didSelectMode mode: AudioEffectMode)
}

/// 可复用的 EQ 模式 CollectionView
class EQModeCollectionView: UIView {

    // MARK: - 属性
    weak var delegate: EQModeCollectionViewDelegate?

    private var currentMode: AudioEffectMode = .normal
    private var isScrollEnabled: Bool = false
    private var itemSize: CGSize = CGSize(width: 64, height: 70)
    private var scrollDirection: UICollectionView.ScrollDirection = .vertical

    // MARK: - 子视图
    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = scrollDirection
        layout.minimumLineSpacing = 10
        layout.minimumInteritemSpacing = 0
        layout.itemSize = itemSize

        let cv = UICollectionView(frame: .zero, collectionViewLayout: layout)
        cv.backgroundColor = .clear
        cv.showsHorizontalScrollIndicator = false
        cv.showsVerticalScrollIndicator = false
        cv.isScrollEnabled = isScrollEnabled
        cv.delegate = self
        cv.dataSource = self
        cv.register(EQModeDetailCell.self, forCellWithReuseIdentifier: EQModeDetailCell.reuseIdentifier)
        cv.contentInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        return cv
    }()

    // MARK: - 初始化
    /// 初始化 EQ 模式 CollectionView
    /// - Parameters:
    ///   - frame: 框架
    ///   - scrollDirection: 滚动方向（默认垂直）
    ///   - itemSize: 单元格大小（默认 64x70）
    ///   - isScrollEnabled: 是否启用滚动（默认 false）
    init(frame: CGRect = .zero,
         scrollDirection: UICollectionView.ScrollDirection = .vertical,
         itemSize: CGSize = CGSize(width: 64, height: 70),
         isScrollEnabled: Bool = false) {
        self.scrollDirection = scrollDirection
        self.itemSize = itemSize
        self.isScrollEnabled = isScrollEnabled
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupUI()
    }

    private func setupUI() {
        backgroundColor = .clear

        addSubview(collectionView)
        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    // MARK: - 公共方法

    /// 设置当前选中的模式
    func setSelectedMode(_ mode: AudioEffectMode, animated: Bool = true) {
        currentMode = mode
        collectionView.reloadData()

        // 滚动到选中的 cell
        let indexPath = IndexPath(item: mode.rawValue, section: 0)
        if scrollDirection == .horizontal {
            collectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: animated)
        } else {
            collectionView.scrollToItem(at: indexPath, at: .centeredVertically, animated: animated)
        }
    }

    /// 获取当前选中的模式
    func getSelectedMode() -> AudioEffectMode {
        return currentMode
    }

    /// 刷新数据
    func reloadData() {
        collectionView.reloadData()
    }

    /// 设置交互启用状态
    func setInteractionEnabled(_ enabled: Bool) {
        collectionView.isUserInteractionEnabled = enabled
        collectionView.alpha = enabled ? 1.0 : 0.5
    }
}

// MARK: - UICollectionViewDataSource
extension EQModeCollectionView: UICollectionViewDataSource {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return AudioEffectMode.allCases.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: EQModeDetailCell.reuseIdentifier, for: indexPath) as? EQModeDetailCell else {
            return UICollectionViewCell()
        }

        guard let mode = AudioEffectMode(rawValue: indexPath.item) else {
            return cell
        }

        let isSelected = mode == currentMode
        cell.configure(with: mode, isSelected: isSelected)

        return cell
    }
}

// MARK: - UICollectionViewDelegate
extension EQModeCollectionView: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let mode = AudioEffectMode(rawValue: indexPath.item) else { return }

        currentMode = mode
        collectionView.reloadData()

        // 滚动到选中的 cell
        if scrollDirection == .horizontal {
            collectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: true)
        }

        delegate?.eqModeCollectionView(self, didSelectMode: mode)
    }
}
