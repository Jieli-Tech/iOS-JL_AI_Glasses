//
//  FeedbackViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/7/21.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import JLLogHelper
import RxSwift
import RxCocoa
import SnapKit
import AVFoundation
import UIKit
import Toast_Swift
import RswiftResources

/// 意见反馈页面
final class FeedbackViewController: BaseViewController {

    // MARK: Constants

    private enum CardLayout {
        static let horizontalMargin: CGFloat = 12
        static let cardPaddingV: CGFloat = 18
        static let cardPaddingH: CGFloat = 12
        static let cardSpacing: CGFloat = 12
        static let mediaCellSize: CGFloat = 72
        static let mediaSpacing: CGFloat = 13
    }

    // MARK: ViewModel

    private let vm = FeedbackViewModel()

    // MARK: ScrollView

    private let scrollView: UIScrollView = {
        let sv = UIScrollView()
        sv.showsVerticalScrollIndicator = false
        sv.keyboardDismissMode = .onDrag
        return sv
    }()

    private let contentView = UIView()

    // MARK: 设备卡片

    private let deviceCard: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 8
        v.clipsToBounds = true
        return v
    }()

    private let deviceTitleLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#242424")
        return lab
    }()

    private let deviceValueLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        lab.textAlignment = .right
        return lab
    }()

    // MARK: 问题分类卡片

    private let categoryCard: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 8
        v.clipsToBounds = true
        return v
    }()

    private let categoryTitleLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#242424")
        return lab
    }()

    private let categoryValueLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        lab.textAlignment = .right
        return lab
    }()

    private let categoryArrowImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    // MARK: 详细说明卡片

    private let descriptionCard: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 8
        v.clipsToBounds = true
        return v
    }()

    private let descTitleLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#242424")
        return lab
    }()

    private let descPlaceholderLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.3)
        lab.numberOfLines = 0
        return lab
    }()

    private lazy var descTextView: UITextView = {
        let tv = UITextView()
        tv.font = UIFont.systemFont(ofSize: 14)
        tv.textColor = UIColor.eHex("#242424")
        tv.backgroundColor = .clear
        tv.isScrollEnabled = false
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0
        tv.allowsEditingTextAttributes = true
        tv.inputAccessoryView = makeFormatToolbar()
        tv.delegate = self
        return tv
    }()

    private let charCountLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        lab.textAlignment = .right
        return lab
    }()

    // MARK: 媒体卡片

    private let mediaCard: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 8
        v.clipsToBounds = true
        return v
    }()

    private let mediaTitleLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#242424")
        return lab
    }()

    private let mediaSeparator: UIView = {
        let v = UIView()
        v.backgroundColor = .clear
        return v
    }()

    private lazy var mediaCollectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: CardLayout.mediaCellSize, height: CardLayout.mediaCellSize)
        layout.minimumInteritemSpacing = CardLayout.mediaSpacing
        layout.minimumLineSpacing = CardLayout.mediaSpacing

        let cv = UICollectionView(frame: .zero, collectionViewLayout: layout)
        cv.backgroundColor = .clear
        cv.showsHorizontalScrollIndicator = false
        cv.register(MediaCell.self, forCellWithReuseIdentifier: MediaCell.reuseID)
        cv.register(MediaAddCell.self, forCellWithReuseIdentifier: MediaAddCell.reuseID)
        cv.delegate = self
        cv.dataSource = self
        cv.isScrollEnabled = true
        return cv
    }()

    // MARK: 提交按钮

    private let submitButton: UIButton = {
        let btn = UIButton(type: .system)
        btn.backgroundColor = UIColor.eHex("#3D9AFF")
        btn.setTitleColor(.white, for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 15)
        btn.layer.cornerRadius = 24
        btn.clipsToBounds = true
        return btn
    }()

    // MARK: 分类选择器（底部弹出）

    private lazy var categorySelectorView: CategorySelectorView = {
        let v = CategorySelectorView()
        v.onSelect = { [weak self] category in
            self?.hideCategorySelector()
            self?.vm.selectCategory(category)
        }
        v.onDismiss = { [weak self] in
            self?.hideCategorySelector()
        }
        return v
    }()

    private lazy var categoryOverlayView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#000000", alpha: 0.3)
        v.alpha = 0
        let tap = UITapGestureRecognizer(target: self, action: #selector(onCategoryOverlayTap))
        v.addGestureRecognizer(tap)
        return v
    }()

    // MARK: Lifecycle

    override func initUI() {
        super.initUI()
        navigationView.title = R.string.localizable.feedback()
        view.backgroundColor = UIColor.eHex("#F4F8FB")
        setupViews()
        setupLocalizedTexts()
        bind()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        tabBarController?.tabBar.isHidden = true
        registerKeyboardNotifications()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        tabBarController?.tabBar.isHidden = false
        unregisterKeyboardNotifications()
    }

    // MARK: Layout

    private func setupViews() {
        // ScrollView
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)

        scrollView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom)
            make.left.right.bottom.equalToSuperview()
        }

        contentView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
            make.width.equalTo(view)
        }

        // 设备卡片
        contentView.addSubview(deviceCard)
        deviceCard.addSubview(deviceTitleLabel)
        deviceCard.addSubview(deviceValueLabel)

        deviceCard.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(CardLayout.cardSpacing)
            make.left.right.equalToSuperview().inset(CardLayout.horizontalMargin)
        }

        deviceTitleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(CardLayout.cardPaddingV)
            make.bottom.equalToSuperview().offset(-17)
            make.left.equalToSuperview().offset(CardLayout.cardPaddingH)
        }

        deviceValueLabel.snp.makeConstraints { make in
            make.centerY.equalTo(deviceTitleLabel)
            make.right.equalToSuperview().offset(-CardLayout.cardPaddingH)
            make.left.greaterThanOrEqualTo(deviceTitleLabel.snp.right).offset(12)
        }

        let deviceTap = UITapGestureRecognizer(target: self, action: #selector(onDeviceCardTap))
        deviceCard.addGestureRecognizer(deviceTap)

        // 问题分类卡片
        contentView.addSubview(categoryCard)
        categoryCard.addSubview(categoryTitleLabel)
        categoryCard.addSubview(categoryValueLabel)
        categoryCard.addSubview(categoryArrowImgv)

        categoryCard.snp.makeConstraints { make in
            make.top.equalTo(deviceCard.snp.bottom).offset(CardLayout.cardSpacing)
            make.left.right.equalToSuperview().inset(CardLayout.horizontalMargin)
        }

        categoryTitleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(CardLayout.cardPaddingV)
            make.bottom.equalToSuperview().offset(-17)
            make.left.equalToSuperview().offset(CardLayout.cardPaddingH)
        }

        categoryArrowImgv.snp.makeConstraints { make in
            make.centerY.equalTo(categoryTitleLabel)
            make.right.equalToSuperview().offset(-CardLayout.cardPaddingH)
            make.width.height.equalTo(16)
        }

        categoryValueLabel.snp.makeConstraints { make in
            make.centerY.equalTo(categoryTitleLabel)
            make.right.equalTo(categoryArrowImgv.snp.left).offset(-4)
            make.left.greaterThanOrEqualTo(categoryTitleLabel.snp.right).offset(12)
        }

        let categoryTap = UITapGestureRecognizer(target: self, action: #selector(onCategoryCardTap))
        categoryCard.addGestureRecognizer(categoryTap)

        // 详细说明卡片
        contentView.addSubview(descriptionCard)
        descriptionCard.addSubview(descTitleLabel)
        descriptionCard.addSubview(descPlaceholderLabel)
        descriptionCard.addSubview(descTextView)
        descriptionCard.addSubview(charCountLabel)

        descriptionCard.snp.makeConstraints { make in
            make.top.equalTo(categoryCard.snp.bottom).offset(10)
            make.left.right.equalToSuperview().inset(CardLayout.horizontalMargin)
        }

        descTitleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(20)
            make.left.equalToSuperview().offset(CardLayout.cardPaddingH)
        }

        descPlaceholderLabel.snp.makeConstraints { make in
            make.top.equalTo(descTitleLabel.snp.bottom).offset(8)
            make.left.equalToSuperview().offset(CardLayout.cardPaddingH)
            make.right.equalToSuperview().offset(-10)
        }

        descTextView.snp.makeConstraints { make in
            make.top.equalTo(descTitleLabel.snp.bottom).offset(6)
            make.left.equalToSuperview().offset(CardLayout.cardPaddingH)
            make.right.equalToSuperview().offset(-10)
            make.height.greaterThanOrEqualTo(80)
        }

        charCountLabel.snp.makeConstraints { make in
            make.top.equalTo(descTextView.snp.bottom).offset(72)
            make.bottom.equalToSuperview().offset(-6)
            make.right.equalToSuperview().offset(-10)
        }

        // 媒体卡片
        contentView.addSubview(mediaCard)
        mediaCard.addSubview(mediaTitleLabel)
        mediaCard.addSubview(mediaCollectionView)

        mediaCard.snp.makeConstraints { make in
            make.top.equalTo(descriptionCard.snp.bottom).offset(CardLayout.cardSpacing)
            make.left.right.equalToSuperview().inset(CardLayout.horizontalMargin)
            make.height.equalTo(133)
        }

        mediaTitleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(20)
            make.left.equalToSuperview().offset(CardLayout.cardPaddingH)
        }

        mediaCollectionView.snp.makeConstraints { make in
            make.top.equalTo(mediaTitleLabel.snp.bottom).offset(16)
            make.left.equalToSuperview().offset(CardLayout.cardPaddingH)
            make.right.equalToSuperview().offset(-CardLayout.cardPaddingH)
            make.height.equalTo(CardLayout.mediaCellSize)
        }

        // 提交按钮
        contentView.addSubview(submitButton)

        submitButton.snp.makeConstraints { make in
            make.top.equalTo(mediaCard.snp.bottom).offset(120)
            make.left.right.equalToSuperview().inset(CardLayout.horizontalMargin)
            make.height.equalTo(48)
            make.bottom.equalToSuperview().offset(-30)
        }
    }

    // MARK: Texts

    private func setupLocalizedTexts() {
        deviceTitleLabel.text = R.string.localizable.device()
        categoryTitleLabel.text = R.string.localizable.category()
        descTitleLabel.text = R.string.localizable.detailedDescription()
        descPlaceholderLabel.text = R.string.localizable.feedbackDescriptionPlaceholder()
        mediaTitleLabel.text = R.string.localizable.addImageVideo()
        submitButton.setTitle(R.string.localizable.submit(), for: .normal)
        charCountLabel.text = vm.charCountText
        categoryArrowImgv.image = R.image.icon_next()
    }

    // MARK: Bindings

    private func bind() {
        // 设备名称
        vm.deviceName
            .bind(to: deviceValueLabel.rx.text)
            .disposed(by: disposeBag)

        // 分类
        vm.selectedCategory
            .bind(to: categoryValueLabel.rx.text)
            .disposed(by: disposeBag)

        // 字符计数
        vm.descriptionText
            .map { [weak self] _ in self?.vm.charCountText ?? "0/200" }
            .bind(to: charCountLabel.rx.text)
            .disposed(by: disposeBag)

        // 占位文字显隐
        descTextView.rx.text.orEmpty
            .map { !$0.isEmpty }
            .bind(to: descPlaceholderLabel.rx.isHidden)
            .disposed(by: disposeBag)

        // 提交按钮
        submitButton.rx.tap
            .subscribe(onNext: { [weak self] in
                self?.vm.submitTap.accept(())
            })
            .disposed(by: disposeBag)

        // 提交校验失败
        vm.submitError
            .subscribe(onNext: { [weak self] error in
                self?.view.makeToast(error.localizedDescription, duration: 2.0, position: .center)
            })
            .disposed(by: disposeBag)

        // 提交成功
        vm.submitSuccess
            .subscribe(onNext: { [weak self] in
                self?.showSubmitSuccess()
            })
            .disposed(by: disposeBag)

        // 媒体刷新
        vm.mediaItems
            .subscribe(onNext: { [weak self] _ in
                self?.mediaCollectionView.reloadData()
            })
            .disposed(by: disposeBag)
    }

    // MARK: - Submit

    /// 本地假成功提示；服务端接口接入后替换为真实结果处理
    private func showSubmitSuccess() {
        view.endEditing(true)
        let toast = StatusToastView()
        toast.show(
            in: view,
            message: R.string.localizable.submittedSuccessfully(),
            icon: R.image.toast_icon_sucess(),
            position: .center,
            duration: 1.5
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self = self,
                  self.view.window != nil,
                  self.navigationController?.topViewController === self else {
                return
            }
            self.navigationController?.popViewController(animated: true)
        }
    }

    // MARK: Keyboard

    private func registerKeyboardNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillShow(_:)),
            name: UIResponder.keyboardWillShowNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWillHide(_:)),
            name: UIResponder.keyboardWillHideNotification,
            object: nil
        )
    }

    private func unregisterKeyboardNotifications() {
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    @objc private func keyboardWillShow(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let keyboardFrame = userInfo[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
              let duration = userInfo[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval else {
            return
        }

        let keyboardHeight = keyboardFrame.height

        UIView.animate(withDuration: duration) { [weak self] in
            self?.scrollView.contentInset.bottom = keyboardHeight
            self?.scrollView.verticalScrollIndicatorInsets.bottom = keyboardHeight
        }
    }

    @objc private func keyboardWillHide(_ notification: Notification) {
        guard let userInfo = notification.userInfo,
              let duration = userInfo[UIResponder.keyboardAnimationDurationUserInfoKey] as? TimeInterval else {
            return
        }

        UIView.animate(withDuration: duration) { [weak self] in
            self?.scrollView.contentInset.bottom = 0
            self?.scrollView.verticalScrollIndicatorInsets.bottom = 0
        }
    }

    // MARK: Device Card Tap

    @objc private func onDeviceCardTap() {
        let alert = UIAlertController(
            title: R.string.localizable.device(),
            message: nil,
            preferredStyle: .alert
        )
        alert.addTextField { [weak self] textField in
            textField.text = self?.vm.deviceName.value
        }
        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))
        alert.addAction(UIAlertAction(title: R.string.localizable.oK(), style: .default) { [weak self] _ in
            guard let name = alert.textFields?.first?.text else { return }
            self?.vm.updateDeviceName(name)
        })
        present(alert, animated: true)
    }

    // MARK: Category Selector

    @objc private func onCategoryCardTap() {
        view.endEditing(true)
        showCategorySelector()
    }

    private func showCategorySelector() {
        view.addSubview(categoryOverlayView)
        view.addSubview(categorySelectorView)

        categoryOverlayView.snp.remakeConstraints { make in
            make.edges.equalToSuperview()
        }

        categorySelectorView.snp.makeConstraints { make in
            make.left.right.bottom.equalToSuperview()
        }

        categorySelectorView.transform = CGAffineTransform(translationX: 0, y: categorySelectorView.bounds.height)

        // Force layout to get correct selector height before animation
        view.layoutIfNeeded()
        let selectorHeight = categorySelectorView.systemLayoutSizeFitting(
            CGSize(width: view.bounds.width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height

        categorySelectorView.snp.remakeConstraints { make in
            make.left.right.equalToSuperview()
            make.top.equalTo(view.snp.bottom)
        }

        categoryOverlayView.alpha = 0
        categorySelectorView.setupSelectedCategory(vm.selectedCategory.value)

        UIView.animate(
            withDuration: 0.3,
            delay: 0,
            usingSpringWithDamping: 0.9,
            initialSpringVelocity: 0,
            options: .curveEaseOut
        ) { [weak self] in
            self?.categoryOverlayView.alpha = 1
            self?.categorySelectorView.transform = CGAffineTransform(translationX: 0, y: -selectorHeight)
        }
    }

    private func hideCategorySelector() {
        UIView.animate(
            withDuration: 0.25,
            delay: 0,
            options: .curveEaseIn
        ) { [weak self] in
            self?.categoryOverlayView.alpha = 0
            self?.categorySelectorView.transform = .identity
        } completion: { [weak self] _ in
            self?.categoryOverlayView.removeFromSuperview()
            self?.categorySelectorView.removeFromSuperview()
        }
    }

    @objc private func onCategoryOverlayTap() {
        hideCategorySelector()
    }

    // MARK: Rich Text Toolbar

    private func makeFormatToolbar() -> UIView {
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: view.bounds.width, height: 44))
        toolbar.barStyle = .default
        toolbar.isTranslucent = true

        let boldBtn = UIBarButtonItem(
            image: UIImage(systemName: "bold"),
            style: .plain,
            target: self,
            action: #selector(toggleBold)
        )
        let italicBtn = UIBarButtonItem(
            image: UIImage(systemName: "italic"),
            style: .plain,
            target: self,
            action: #selector(toggleItalic)
        )
        let underlineBtn = UIBarButtonItem(
            image: UIImage(systemName: "underline"),
            style: .plain,
            target: self,
            action: #selector(toggleUnderlineFormat)
        )
        let flex = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let doneBtn = UIBarButtonItem(
            title: R.string.localizable.done(),
            style: .done,
            target: self,
            action: #selector(dismissKeyboard)
        )

        toolbar.items = [boldBtn, italicBtn, underlineBtn, flex, doneBtn]
        return toolbar
    }

    @objc private func toggleBold() {
        toggleTrait(.traitBold)
    }

    @objc private func toggleItalic() {
        toggleTrait(.traitItalic)
    }

    @objc private func toggleUnderlineFormat() {
        let current = descTextView.typingAttributes[.underlineStyle] as? Int ?? 0
        if current == NSUnderlineStyle.single.rawValue {
            descTextView.typingAttributes[.underlineStyle] = 0
        } else {
            descTextView.typingAttributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
    }

    private func toggleTrait(_ trait: UIFontDescriptor.SymbolicTraits) {
        guard let currentFont = descTextView.typingAttributes[.font] as? UIFont else { return }
        let descriptor = currentFont.fontDescriptor
        let hasTrait = descriptor.symbolicTraits.contains(trait)
        var newTraits = descriptor.symbolicTraits
        if hasTrait {
            newTraits.remove(trait)
        } else {
            newTraits.insert(trait)
        }
        guard let newDescriptor = descriptor.withSymbolicTraits(newTraits) else { return }
        let newFont = UIFont(descriptor: newDescriptor, size: currentFont.pointSize)
        descTextView.typingAttributes[.font] = newFont
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }
}

// MARK: UITextViewDelegate

extension FeedbackViewController: UITextViewDelegate {
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        let newText = (textView.text as NSString).replacingCharacters(in: range, with: text)
        return newText.count <= FeedbackViewModel.maxCharCount
    }

    func textViewDidChange(_ textView: UITextView) {
        vm.descriptionText.accept(textView.text)
    }
}

// MARK: UICollectionViewDataSource / Delegate

extension FeedbackViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        let mediaCount = vm.mediaItems.value.count
        return mediaCount < FeedbackViewModel.maxMediaCount ? mediaCount + 1 : mediaCount
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let mediaCount = vm.mediaItems.value.count
        if indexPath.item < mediaCount {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: MediaCell.reuseID, for: indexPath) as! MediaCell
            let item = vm.mediaItems.value[indexPath.item]
            cell.configure(with: item.image)
            cell.onDelete = { [weak self] in
                self?.vm.removeMediaItem(at: indexPath.item)
            }
            return cell
        } else {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: MediaAddCell.reuseID, for: indexPath) as! MediaAddCell
            return cell
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let mediaCount = vm.mediaItems.value.count
        if indexPath.item == mediaCount {
            showMediaPicker()
        }
    }

    // MARK: Media Picker (Action Sheet)

    private func showMediaPicker() {
        let alert = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)

        alert.addAction(UIAlertAction(title: R.string.localizable.takePhoto(), style: .default) { [weak self] _ in
            self?.openCamera(for: .photo)
        })

        alert.addAction(UIAlertAction(title: R.string.localizable.recordVideo(), style: .default) { [weak self] _ in
            self?.openCamera(for: .video)
        })

        alert.addAction(UIAlertAction(title: R.string.localizable.chooseFromAlbum(), style: .default) { [weak self] _ in
            self?.openPhotoLibrary()
        })

        alert.addAction(UIAlertAction(title: R.string.localizable.cancel(), style: .cancel))

        // iPad 适配
        if let popover = alert.popoverPresentationController {
            popover.sourceView = mediaCollectionView
            popover.sourceRect = mediaCollectionView.bounds
        }

        present(alert, animated: true)
    }

    private func openCamera(for mediaType: UIImagePickerController.CameraCaptureMode) {
        let permissions: [AppPermission] = mediaType == .video ? [.camera, .microphone] : [.camera]
        PermissionManager.shared.require(permissions, from: self) { [weak self] in
            self?.presentCameraPicker(for: mediaType)
        }
    }

    private func presentCameraPicker(for mediaType: UIImagePickerController.CameraCaptureMode) {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            JLLogManager.logLevel(.DEBUG, content: "[Feedback] 相机不可用")
            return
        }
        let picker = UIImagePickerController()
        picker.delegate = self
        picker.sourceType = .camera
        // 根据 captureMode 设置 mediaTypes，否则设置 video mode 时会 crash
        picker.mediaTypes = mediaType == .video ? ["public.movie"] : ["public.image"]
        picker.cameraCaptureMode = mediaType
        picker.allowsEditing = false
        picker.modalPresentationStyle = .fullScreen
        present(picker, animated: true)
    }

    private func openPhotoLibrary() {
        PermissionManager.shared.require([.photoLibrary], from: self) { [weak self] in
            self?.presentPhotoLibraryPicker()
        }
    }

    private func presentPhotoLibraryPicker() {
        guard UIImagePickerController.isSourceTypeAvailable(.photoLibrary) else {
            return
        }
        let picker = UIImagePickerController()
        picker.delegate = self
        picker.sourceType = .photoLibrary
        picker.mediaTypes = UIImagePickerController.availableMediaTypes(for: .photoLibrary) ?? ["public.image"]
        picker.allowsEditing = false
        present(picker, animated: true)
    }
}

// MARK: UIImagePickerControllerDelegate

extension FeedbackViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        if let image = info[.originalImage] as? UIImage {
            vm.addMediaItem(image)
        } else if let videoURL = info[.mediaURL] as? URL {
            // 从视频提取缩略图作为 media item
            let asset = AVAsset(url: videoURL)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            let cgImage = try? generator.copyCGImage(at: .zero, actualTime: nil)
            if let cg = cgImage {
                let thumbnail = UIImage(cgImage: cg)
                vm.addMediaItem(thumbnail)
            }
        }
        picker.dismiss(animated: true)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }
}

// MARK: Media Cell

final class MediaCell: UICollectionViewCell {
    static let reuseID = "MediaCell"

    var onDelete: (() -> Void)?

    private let previewImgv: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFill
        imgv.clipsToBounds = true
        imgv.layer.cornerRadius = 4
        return imgv
    }()

    private lazy var deleteBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.login_icon_delete_nol(), for: .normal)
        btn.addTarget(self, action: #selector(onDeleteTap), for: .touchUpInside)
        return btn
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(previewImgv)
        contentView.addSubview(deleteBtn)

        previewImgv.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        deleteBtn.snp.makeConstraints { make in
            make.top.right.equalToSuperview().inset(-6)
            make.width.height.equalTo(20)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with image: UIImage) {
        previewImgv.image = image
    }

    @objc private func onDeleteTap() {
        onDelete?()
    }
}

// MARK: Media Add Cell

final class MediaAddCell: UICollectionViewCell {
    static let reuseID = "MediaAddCell"

    private let bgView: UIView = {
        let v = UIView()
        v.backgroundColor = UIColor.eHex("#E7E7E7")
        v.layer.cornerRadius = 4
        return v
    }()

    private let addIcon: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        return imgv
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(bgView)
        bgView.addSubview(addIcon)

        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        addIcon.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(24)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        addIcon.image = R.image.feedback_icon_add()
    }
}

// MARK: Category Selector View

final class CategorySelectorView: UIView {

    // MARK: Properties

    var onSelect: ((String) -> Void)?
    var onDismiss: (() -> Void)?

    private let categories: [String] = FeedbackViewModel.categories
    private var selectedCategory: String = ""

    // MARK: UI

    private let bgView: UIView = {
        let v = UIView()
        v.backgroundColor = .white
        v.layer.cornerRadius = 16
        v.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        v.clipsToBounds = true
        return v
    }()

    private let closeBtn: UIButton = {
        let btn = UIButton(type: .custom)
        btn.setImage(R.image.icon_close_16(), for: .normal)
        return btn
    }()

    private let titleLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return lab
    }()

    private let stackView: UIStackView = {
        let sv = UIStackView()
        sv.axis = .vertical
        sv.spacing = 34
        sv.distribution = .fill
        return sv
    }()

    private var rowViews: [CategoryRowView] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        addSubview(bgView)
        bgView.addSubview(titleLabel)
        bgView.addSubview(closeBtn)
        bgView.addSubview(stackView)

        bgView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
        }

        closeBtn.snp.makeConstraints { make in
            make.centerY.equalTo(titleLabel)
            make.right.equalToSuperview().offset(-12)
            make.width.height.equalTo(16)
        }

        stackView.snp.makeConstraints { make in
            make.top.equalTo(closeBtn.snp.bottom).offset(32)
            make.left.equalToSuperview().offset(24)
            make.right.equalToSuperview().offset(-12)
            make.bottom.equalTo(bgView.safeAreaLayoutGuide).offset(-20)
        }

        // Title
        titleLabel.text = R.string.localizable.category()

        // Create rows
        for cat in categories {
            let row = CategoryRowView()
            row.categoryLabel.text = cat
            row.onTap = { [weak self] in
                self?.handleSelect(cat)
            }
            stackView.addArrangedSubview(row)
            rowViews.append(row)
        }

        // Close button
        closeBtn.addTarget(self, action: #selector(handleDismiss), for: .touchUpInside)


    }

    func setupSelectedCategory(_ category: String) {
        selectedCategory = category
        for row in rowViews {
            let isSelected = row.categoryLabel.text == category
            row.categoryLabel.textColor = isSelected
                ? UIColor.eHex("#3D9AFF")
                : UIColor.eHex("#000000", alpha: 0.9)
            row.checkIcon.isHidden = !isSelected
        }
    }

    @objc private func handleSelect(_ category: String) {
        setupSelectedCategory(category)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.onSelect?(category)
        }
    }

    @objc private func handleDismiss() {
        onDismiss?()
    }


}

// MARK: Category Row View

final class CategoryRowView: UIView {

    var onTap: (() -> Void)?

    let categoryLabel: UILabel = {
        let lab = UILabel()
        lab.font = UIFont.systemFont(ofSize: 15, weight: .medium)
        lab.textColor = UIColor.eHex("#000000", alpha: 0.9)
        return lab
    }()

    let checkIcon: UIImageView = {
        let imgv = UIImageView()
        imgv.contentMode = .scaleAspectFit
        imgv.isHidden = true
        return imgv
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(categoryLabel)
        addSubview(checkIcon)

        categoryLabel.snp.makeConstraints { make in
            make.top.bottom.left.equalToSuperview()
            make.height.equalTo(21)
        }

        checkIcon.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.right.equalToSuperview()
            make.width.height.equalTo(24)
        }

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tap)

        checkIcon.image = R.image.icon_choose()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func handleTap() {
        onTap?()
    }
}
