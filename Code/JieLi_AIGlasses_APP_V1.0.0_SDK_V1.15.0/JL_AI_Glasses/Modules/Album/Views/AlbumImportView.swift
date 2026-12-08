//
//  AlbumImportView.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/5/20.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import RxRelay
import RxSwift
import RswiftResources
import SnapKit

class AlbumImportView: BaseView {

    enum ImportViewState {
        case normal
        case loading
        case success
        case error
        
        func loadImage() -> UIImage? {
            switch self {
            case .normal:
                return R.image.photo_icon_input()
            case .loading:
                return R.image.photo_icon_images()
            case .success:
                return R.image.icon_sucess_20()
            case .error:
                return R.image.icon_fail_20()
            }
        }
    }
    
    // MARK: - 回调
    var onSelectFileTapped: (() -> Void)?
    var onShowGuidanceTapped: (() -> Void)?

    // MARK: - 子视图
    private let imgv: UIImageView = {
        let imgv = UIImageView()
        imgv.image = R.image.photo_icon_input()
        return imgv
    }()

    private let titleLab: UILabel = {
        let lab = UILabel()
        lab.text = R.string.localizable.importDeviceFiles()
        lab.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        lab.textColor = .eHex("#000000", alpha: 0.7)
        return lab
    }()

    private let usbStatusLab: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        lab.textColor = .eHex("#3D9AFF")
        lab.isHidden = true
        return lab
    }()

    private lazy var selectFileBtn: UIButton = {
        let btn = UIButton()
        btn.setTitle(R.string.localizable.selectFile(), for: .normal)
        btn.setTitleColor(.eHex("#3D9AFF"), for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        btn.backgroundColor = .white
        btn.layer.cornerRadius = 13
        btn.layer.masksToBounds = true
        btn.addTarget(self, action: #selector(selectFileButtonTapped), for: .touchUpInside)
        return btn
    }()
    
    private let progressLab: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        lab.textColor = .eHex("#000000", alpha: 0.7)
        lab.text = R.string.localizable.transfering()
        lab.isHidden = true
        return lab
    }()
    
    private var completionRateLab: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        lab.textColor = .eHex("#000000", alpha: 0.5)
        lab.isHidden = true
        return lab
    }()

    private var progressView: UIProgressView = {
        let view = UIProgressView()
        view.progressTintColor = .eHex("#3D9AFF")
        view.trackTintColor = .eHex("#CDD5E0")
        view.progress = 0
        view.isHidden = true
        return view
    }()
    
    private var reTryBtn: UIButton = {
        let btn = UIButton()
        btn.setTitle(R.string.localizable.retry(), for: .normal)
        btn.setTitleColor(.eHex("#F53F3F"), for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        btn.backgroundColor = .white
        btn.layer.cornerRadius = 13
        btn.layer.masksToBounds = true
        btn.isHidden = true
        return btn
    }()
    
    
    // MARK: - 初始化
    override func initUI() {
        super.initUI()
        setupUI()
    }

    private func setupUI() {
        backgroundColor = .eHex("#E1E9F3", alpha: 1.0)
        layer.cornerRadius = 8
        layer.masksToBounds = true
        layer.borderWidth = 1
        layer.borderColor = UIColor.eHex("#D8E4F4", alpha: 1.0).cgColor

        addSubview(imgv)
        addSubview(titleLab)
        addSubview(usbStatusLab)
        addSubview(selectFileBtn)
        addSubview(progressLab)
        addSubview(completionRateLab)
        addSubview(progressView)
        addSubview(reTryBtn)

        setupConstraints()
    }

    private func setupConstraints() {
        imgv.snp.makeConstraints { make in
            make.width.height.equalTo(20)
            make.centerY.equalToSuperview()
            make.left.equalToSuperview().inset(14)
        }

        titleLab.snp.makeConstraints { make in
            make.left.equalTo(imgv.snp.right).offset(6)
            make.centerY.equalTo(imgv)
            make.height.equalTo(22)
        }

        usbStatusLab.snp.makeConstraints { make in
            make.left.equalTo(titleLab.snp.right).offset(8)
            make.centerY.equalTo(titleLab)
            make.height.equalTo(18)
        }

        selectFileBtn.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(14)
            make.centerY.equalTo(imgv)
            make.width.equalTo(80)
            make.height.equalTo(26)
        }
        
        progressLab.snp.makeConstraints { make in
            make.left.equalTo(imgv.snp.right).offset(6)
            make.top.equalToSuperview().inset(10)
            make.height.equalTo(18)
        }
        
        progressView.snp.makeConstraints { make in
            make.left.equalTo(imgv.snp.right).offset(6)
            make.top.equalTo(progressLab.snp.bottom).offset(6)
            make.right.equalToSuperview().inset(16)
            make.height.equalTo(4)
        }

        completionRateLab.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(16)
            make.centerY.equalTo(progressLab.snp.centerY)
            make.height.equalTo(20)
        }
        
        reTryBtn.snp.makeConstraints { make in
            make.right.equalToSuperview().inset(14)
            make.centerY.equalTo(imgv)
            make.width.equalTo(56)
            make.height.equalTo(26)
        }
        
    }

    @objc private func selectFileButtonTapped() {
        onShowGuidanceTapped?()
    }

    // MARK: - USB 设备状态

    func updateUSBDevice(_ device: USBDevice?) {
        if let device = device {
            usbStatusLab.isHidden = false
            let formatter = ByteCountFormatter.string(fromByteCount: device.freeSpace, countStyle: .file)
            usbStatusLab.text = "\(device.name) · \(formatter) " + R.string.localizable.available()
        } else {
            usbStatusLab.isHidden = true
        }
    }
    
    func updateState(_ state: ImportViewState) {
        backgroundColor = .eHex("#E1E9F3", alpha: 1.0)
        layer.cornerRadius = 8
        layer.masksToBounds = true
        layer.borderWidth = 1
        layer.borderColor = UIColor.eHex("#D8E4F4", alpha: 1.0).cgColor
        imgv.image = state.loadImage()
        switch state {
        case .normal:
            progressLab.isHidden = true
            completionRateLab.isHidden = true
            progressView.isHidden = true
            reTryBtn.isHidden = true
            titleLab.isHidden = false
            selectFileBtn.isHidden = false
            titleLab.text = R.string.localizable.importDeviceFiles()
        case .loading:
            progressLab.isHidden = false
            completionRateLab.isHidden = false
            progressView.isHidden = false
            reTryBtn.isHidden = true
            titleLab.isHidden = true
            selectFileBtn.isHidden = true
        case .success:
            progressLab.isHidden = true
            completionRateLab.isHidden = true
            progressView.isHidden = true
            reTryBtn.isHidden = true
            titleLab.isHidden = false
            selectFileBtn.isHidden = true
        case .error:
            progressLab.isHidden = true
            completionRateLab.isHidden = true
            progressView.isHidden = true
            reTryBtn.isHidden = false
            backgroundColor = .eHex("#FFECE8", alpha: 1.0)
            layer.cornerRadius = 8
            layer.masksToBounds = true
            layer.borderWidth = 1
            layer.borderColor = UIColor.eHex("#F4D8D8", alpha: 1.0).cgColor
            titleLab.text = R.string.localizable.fileTransferFailed()
        }
    }
    
    func updateProgress(_ total: Int, _ current: Int) {
        progressView.progress = Float(current) / Float(total)
        completionRateLab.text = "\(current)/\(total)"
        updateState(.loading)
    }
    func updateSuccess(_ total:Int) {
        titleLab.text = R.string.localizable.dfilesTransferred(total)
        updateState(.success)
    }
}
