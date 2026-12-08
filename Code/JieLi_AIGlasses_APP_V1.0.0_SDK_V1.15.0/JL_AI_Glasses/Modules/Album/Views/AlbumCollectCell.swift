//
//  AlbumCollectCell.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/12.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources

/// 相册收藏单元格
class AlbumCollectCell: UICollectionViewCell {

    static let reuseIdentifier = "AlbumCollectCell"

    // MARK: - 子视图

    /// 缩略图
    private let thumbnailImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFill
        imgv.clipsToBounds = true
        imgv.layer.cornerRadius = 8
        imgv.backgroundColor = UIColor.eHex("#F5F5F5")
        return imgv
    }()

    /// 视频播放图标
    private let playIconImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.photo_icon_play_24()
        imgv.contentMode = .scaleAspectFit
        imgv.isHidden = true
        return imgv
    }()

    /// 视频时长容器（用于添加边距和圆角）
    private let durationContainer: UIView = {
        let view = UIView()
        view.backgroundColor = .eHex("#000000", alpha: 0.4)
        view.layer.cornerRadius = 4
        view.isHidden = true
        return view
    }()

    /// 视频时长标签
    private let durationLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont.systemFont(ofSize: 10, weight: .medium)
        label.textColor = .white
        label.textAlignment = .center
        return label
    }()

    /// 编辑模式选中框
    private let checkboxImageView: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        imgv.isHidden = true
        return imgv
    }()

    // MARK: - 属性

    /// 当前配置的媒体项 ID（用于异步缩略图回调时防止 Cell 复用错位）
    private var currentItemId: String?

    /// 是否是视频
    var isVideo: Bool = false {
        didSet {
            playIconImageView.isHidden = !isVideo
            durationContainer.isHidden = !isVideo
        }
    }

    /// 是否处于编辑模式
    var isEditing: Bool = false {
        didSet {
            checkboxImageView.isHidden = !isEditing
        }
    }

    /// 编辑模式下是否被选中
    var isItemSelected: Bool = false {
        didSet {
            checkboxImageView.image = isItemSelected ? R.image.photo_icon_choose_sel() : R.image.photo_icon_choose_nor()
        }
    }

    // MARK: - 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - UI 设置

    private func setupUI() {
        contentView.addSubview(thumbnailImageView)
        contentView.addSubview(playIconImageView)
        contentView.addSubview(durationContainer)
        durationContainer.addSubview(durationLabel)

        contentView.addSubview(checkboxImageView)

        thumbnailImageView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        playIconImageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(24)
        }

        durationContainer.snp.makeConstraints { make in
            make.right.bottom.equalToSuperview().inset(4)
        }

        durationLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 2, left: 4, bottom: 2, right: 4))
        }

        checkboxImageView.snp.makeConstraints { make in
            make.top.right.equalToSuperview().inset(2)
            make.width.height.equalTo(20)
        }
    }

    // MARK: - 配置方法

    /// 配置单元格
    /// 内存缓存命中时直接显示，未命中时由 Cell 按需异步加载，避免一次性加载全部缩略图
    /// - Parameter displayItem: 展示项
    func configure(with displayItem: AlbumMediaDisplayItem) {
        currentItemId = displayItem.id
        thumbnailImageView.image = displayItem.thumbnail
        isVideo = displayItem.isVideo
        durationLabel.text = displayItem.formattedDuration

        guard displayItem.thumbnail == nil else { return }

        AlbumMediaCacheManager.shared.loadThumbnail(for: displayItem.item) { [weak self] image in
            guard let self = self,
                  self.currentItemId == displayItem.id,
                  let image = image else { return }
            self.thumbnailImageView.image = image
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentItemId = nil
        thumbnailImageView.image = nil
        isVideo = false
        durationLabel.text = nil
        isEditing = false
        isItemSelected = false
    }
}
