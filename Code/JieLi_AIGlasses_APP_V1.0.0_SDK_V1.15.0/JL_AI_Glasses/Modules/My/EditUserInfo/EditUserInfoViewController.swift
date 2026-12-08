//
//  EditUserInfoViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxCocoa
import RxSwift
import SnapKit
import UIKit
import Kingfisher
import Toast_Swift
import BRPickerView
import RswiftResources

final class EditUserInfoViewController: BaseViewController {

    // MARK: - ViewModel

    private var vm: EditUserInfoViewModel!

    // MARK: - Callbacks

    var onProfileUpdated: (() -> Void)?

    // MARK: - Rx relays

    private let avatarTapRelay = PublishRelay<Void>()
    private let usernameTapRelay = PublishRelay<Void>()
    private let genderTapRelay = PublishRelay<Void>()
    private let birthdayTapRelay = PublishRelay<Void>()

    // MARK: - UI - Card

    private let cardView = UIView()

    // 头像行
    private let avatarRow = UIView()
    private let avatarLeftLabel = UILabel()
    private let avatarImgView = UIImageView()
    private let avatarArrow = UIImageView()

    // 分隔线 1
    private let divider1 = UIView()

    // 用户名行
    private let usernameRow = UIView()
    private let usernameLeftLabel = UILabel()
    private let usernameValueLabel = UILabel()
    private let usernameArrow = UIImageView()

    // 分隔线 2
    private let divider2 = UIView()

    // 性别行
    private let genderRow = UIView()
    private let genderLeftLabel = UILabel()
    private let genderValueLabel = UILabel()
    private let genderArrow = UIImageView()

    // 分隔线 3
    private let divider3 = UIView()

    // 生日行
    private let birthdayRow = UIView()
    private let birthdayLeftLabel = UILabel()
    private let birthdayValueLabel = UILabel()
    private let birthdayArrow = UIImageView()

    // MARK: - Lifecycle

    override func initUI() {
        super.initUI()
        navigationView.title = R.string.localizable.editProfile()
        view.backgroundColor = UIColor.eHex("#F5F9FC")
        setupViews()
        bind()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        vm.loadUserInfo()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if vm.isDirty { submitProfile() }
    }

    // MARK: - Layout

    private func setupViews() {
        // 白色卡片
        cardView.backgroundColor = .white
        cardView.layer.cornerRadius = 8
        cardView.clipsToBounds = true
        view.addSubview(cardView)
        cardView.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(12)
            mk.top.equalTo(navigationView.snp.bottom).offset(17)
        }

        // 头像行
        setupRow(avatarRow, leftLabel: avatarLeftLabel, valueLabel: nil,
                 arrow: avatarArrow, container: cardView, previousAnchor: cardView)
        avatarLeftLabel.text = R.string.localizable.avatar()
        avatarRow.addSubview(avatarImgView)
        avatarImgView.contentMode = .scaleAspectFill
        avatarImgView.layer.cornerRadius = 18
        avatarImgView.clipsToBounds = true
        avatarImgView.backgroundColor = UIColor.eHex("#F0F0F0")
        avatarImgView.snp.makeConstraints { mk in
            mk.right.equalTo(avatarArrow.snp.left).offset(-6)
            mk.centerY.equalToSuperview()
            mk.width.height.equalTo(36)
        }

        let avatarTap = UITapGestureRecognizer(target: self, action: #selector(avatarRowTapped))
        avatarRow.addGestureRecognizer(avatarTap)

        // 分隔线 1
        divider1.backgroundColor = UIColor.eHex("#000000", alpha: 0.08)
        cardView.addSubview(divider1)
        divider1.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(12)
            mk.top.equalTo(avatarRow.snp.bottom).offset(9)
            mk.height.equalTo(1)
        }

        // 用户名行
        setupRow(usernameRow, leftLabel: usernameLeftLabel, valueLabel: usernameValueLabel,
                 arrow: usernameArrow, container: cardView, previousAnchor: divider1)
        usernameLeftLabel.text = R.string.localizable.username()
        usernameValueLabel.snp.makeConstraints { mk in
            mk.right.equalTo(usernameArrow.snp.left).offset(-2)
            mk.centerY.equalToSuperview()
            mk.left.greaterThanOrEqualTo(usernameLeftLabel.snp.right).offset(20)
        }

        let usernameTap = UITapGestureRecognizer(target: self, action: #selector(usernameRowTapped))
        usernameRow.addGestureRecognizer(usernameTap)

        // 分隔线 2
        divider2.backgroundColor = UIColor.eHex("#000000", alpha: 0.08)
        cardView.addSubview(divider2)
        divider2.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(12)
            mk.top.equalTo(usernameRow.snp.bottom).offset(17)
            mk.height.equalTo(1)
        }

        // 性别行
        setupRow(genderRow, leftLabel: genderLeftLabel, valueLabel: genderValueLabel,
                 arrow: genderArrow, container: cardView, previousAnchor: divider2)
        genderLeftLabel.text = R.string.localizable.gender()

        let genderTap = UITapGestureRecognizer(target: self, action: #selector(genderRowTapped))
        genderRow.addGestureRecognizer(genderTap)

        // 分隔线 3
        divider3.backgroundColor = UIColor.eHex("#000000", alpha: 0.08)
        cardView.addSubview(divider3)
        divider3.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(12)
            mk.top.equalTo(genderRow.snp.bottom).offset(14)
            mk.height.equalTo(1)
        }

        // 生日行
        setupRow(birthdayRow, leftLabel: birthdayLeftLabel, valueLabel: birthdayValueLabel,
                 arrow: birthdayArrow, container: cardView, previousAnchor: divider3)
        birthdayLeftLabel.text = R.string.localizable.birthday()

        let birthdayTap = UITapGestureRecognizer(target: self, action: #selector(birthdayRowTapped))
        birthdayRow.addGestureRecognizer(birthdayTap)

        birthdayRow.snp.makeConstraints { mk in
            mk.bottom.equalToSuperview().offset(-18)
        }
    }

    /// 创建一行的约束
    private func setupRow(_ row: UIView, leftLabel: UILabel, valueLabel: UILabel?,
                          arrow: UIImageView, container: UIView, previousAnchor: UIView) {
        container.addSubview(row)
        row.snp.makeConstraints { mk in
            mk.left.right.equalToSuperview().inset(12)
            if previousAnchor === container {
                mk.top.equalToSuperview().offset(10)
            } else {
                mk.top.equalTo(previousAnchor.snp.bottom).offset(17)
            }
            mk.height.greaterThanOrEqualTo(36)
        }

        // 左侧 label
        leftLabel.font = .systemFont(ofSize: 15, weight: .medium)
        leftLabel.textColor = UIColor.eHex("#242424")
        row.addSubview(leftLabel)
        leftLabel.snp.makeConstraints { mk in
            mk.left.equalToSuperview()
            mk.centerY.equalToSuperview()
            mk.top.equalToSuperview().offset(7)
            mk.bottom.equalToSuperview().offset(-7)
        }

        // 右侧箭头
        arrow.image = R.image.icon_next()
        arrow.contentMode = .scaleAspectFit
        row.addSubview(arrow)
        arrow.snp.makeConstraints { mk in
            mk.right.equalToSuperview()
            mk.centerY.equalToSuperview()
            mk.width.height.equalTo(16)
        }

        // 右侧 value label
        if let vl = valueLabel {
            vl.font = .systemFont(ofSize: 14, weight: .medium)
            vl.textColor = UIColor.eHex("#000000", alpha: 0.6)
            vl.textAlignment = .right
            row.addSubview(vl)
            vl.snp.makeConstraints { mk in
                mk.right.equalTo(arrow.snp.left).offset(-2)
                mk.centerY.equalToSuperview()
                mk.left.greaterThanOrEqualTo(leftLabel.snp.right).offset(20)
            }
        }
    }

    // MARK: - Bind

    private func bind() {
        vm = EditUserInfoViewModel()

        let input = EditUserInfoViewModel.Input(
            avatarTap: avatarTapRelay.asObservable(),
            usernameTap: usernameTapRelay.asObservable(),
            genderTap: genderTapRelay.asObservable(),
            birthdayTap: birthdayTapRelay.asObservable()
        )
        let output = vm.transform(input: input)

        // 头像
        output.avatarDisplayImage.drive(onNext: { [weak self] img in
            guard let self = self, let img = img else { return }
            // 本地已保存头像时取消远程加载，避免网络图覆盖本地头像
            self.avatarImgView.kf.cancelDownloadTask()
            self.avatarImgView.image = img
        }).disposed(by: disposeBag)

        output.avatarURL.drive(onNext: { [weak self] urlStr in
            guard let self = self, let s = urlStr, let url = URL(string: s) else { return }
            self.avatarImgView.kf.setImage(with: url, placeholder: R.image.picture_default())
        }).disposed(by: disposeBag)

        // 用户名
        output.username.drive(usernameValueLabel.rx.text).disposed(by: disposeBag)

        // 性别
        output.genderText.drive(genderValueLabel.rx.text).disposed(by: disposeBag)

        // 生日
        output.birthdayText.drive(birthdayValueLabel.rx.text).disposed(by: disposeBag)

        // 导航
        output.navigateToAvatarEdit.emit(onNext: { [weak self] in
            self?.showAvatarActionSheet()
        }).disposed(by: disposeBag)

        output.navigateToUsernameEdit.emit(onNext: { [weak self] name in
            self?.showUsernamePop(name: name)
        }).disposed(by: disposeBag)

        output.navigateToGenderEdit.emit(onNext: { [weak self] current in
            self?.showGenderPop(current: current)
        }).disposed(by: disposeBag)

        output.navigateToBirthdayEdit.emit(onNext: { [weak self] date in
            self?.showBirthdayPicker(current: date)
        }).disposed(by: disposeBag)

        output.errorMessage.emit(onNext: { [weak self] msg in
            self?.showErrorToast(msg)
        }).disposed(by: disposeBag)
    }

    // MARK: - Avatar

    @objc private func avatarRowTapped() {
        avatarTapRelay.accept(())
    }

    private func showAvatarActionSheet() {
        let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)

        sheet.addAction(UIAlertAction(title: R.string.localizable.takePhoto(), style: .default) { [weak self] _ in
            PermissionManager.shared.require([.camera], from: self) { [weak self] in
                DispatchQueue.main.async {
                    self?.showImagePicker(sourceType: .camera)
                }
            }
        })

        sheet.addAction(UIAlertAction(title: R.string.localizable.chooseFromAlbum(), style: .default) { [weak self] _ in
            PermissionManager.shared.require([.photoLibrary], from: self) { [weak self] in
                DispatchQueue.main.async {
                    self?.showImagePicker(sourceType: .photoLibrary)
                }
            }
        })

        sheet.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))

        present(sheet, animated: true)
    }

    private func showImagePicker(sourceType: UIImagePickerController.SourceType) {
        guard UIImagePickerController.isSourceTypeAvailable(sourceType) else { return }
        let picker = UIImagePickerController()
        picker.sourceType = sourceType
        picker.delegate = self
        picker.allowsEditing = false
        present(picker, animated: true)
    }

    // MARK: - Username

    @objc private func usernameRowTapped() {
        usernameTapRelay.accept(())
    }

    private func showUsernamePop(name: String) {
        dismissKeyboard()
        let pop = EditUsernamePopView()
        pop.show(in: view, currentName: name) { [weak self] newName in
            self?.vm.updateUsername(newName)
        }
    }

    // MARK: - Gender

    @objc private func genderRowTapped() {
        genderTapRelay.accept(())
    }

    private func showGenderPop(current: Gender?) {
        dismissKeyboard()
        let pop = EditGenderPopView()
        pop.show(in: view, currentGender: current) { [weak self] gender in
            self?.vm.updateGender(gender)
        }
    }

    // MARK: - Birthday

    @objc private func birthdayRowTapped() {
        birthdayTapRelay.accept(())
    }

    private func showBirthdayPicker(current: Date?) {
        dismissKeyboard()
        let calendar = Calendar.current
        let currentYear = calendar.component(.year, from: Date())
        let picker = BirthdayPickerView(minYear: 1940, maxYear: currentYear) { [weak self] date in
            self?.vm.updateBirthday(date)
        }
        // 设置默认选中日期
        if let current = current {
            picker.picker.selectDate = current
        }
        picker.show()
    }

    // MARK: - Submit

    private func submitProfile() {
        let data = vm.collectSubmitData()
        UserService.shared.updateUserInfo(
            username: data.username,
            gender: data.gender,
            birthday: data.birthday
        ) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    self?.onProfileUpdated?()
                case .failure(let e):
                    JLLogManager.logLevel(.ERROR, content: "更新资料失败: \(e.localizedDescription)")
                }
            }
        }
    }
    private func showErrorToast(_ msg: String) {
        view.makeToast(msg, duration: 2.0, position: .center)
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }
}

// MARK: - UIImagePickerControllerDelegate

extension EditUserInfoViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {

    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        guard let image = info[.originalImage] as? UIImage else {
            picker.dismiss(animated: true)
            return
        }
        picker.dismiss(animated: true) { [weak self] in
            self?.showAvatarCrop(image: image)
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }

    private func showAvatarCrop(image: UIImage) {
        let cropVC = AvatarCropViewController(image: image) { [weak self] croppedImage in
            self?.vm.updateAvatar(croppedImage)
        }
        navigationController?.pushViewController(cropVC, animated: true)
    }
}
