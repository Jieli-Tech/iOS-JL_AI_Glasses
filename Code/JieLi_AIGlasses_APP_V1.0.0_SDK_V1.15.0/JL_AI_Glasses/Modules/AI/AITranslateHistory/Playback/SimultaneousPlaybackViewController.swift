//
//  SimultaneousPlaybackViewController.swift
//  JL_AI_Glasses
//
//  Created by EzioChan on 2026/8/17.
//  Copyright © 2026 www.zh-jieli.com. All rights reserved.
//

import UIKit
import SnapKit
import RswiftResources
import RxSwift
import RxCocoa
import RxRelay
import Toast_Swift
import JLLogHelper

/// 同声传译播放详情页
final class SimultaneousPlaybackViewController: BaseViewController {

    var sessionId: String = ""

    private let vm = SimultaneousPlaybackViewModel()
    private let textView = PlaybackTextView()
    private let progressBar = PlaybackProgressBar()
    private let currentTimeLab = UILabel()
    private let totalTimeLab = UILabel()
    private let playButton = UIButton(type: .custom)

    override func initData() {
        super.initData()
        if let session = TranslationDataManager.shared.session(with: sessionId) {
            navigationView.title = Self.dateFormatter.string(from: session.createdAt)
        } else {
            navigationView.title = R.string.localizable.simultaneousInterpretation()
        }
    }

    override func initUI() {
        super.initUI()
        view.backgroundColor = .white

        currentTimeLab.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        currentTimeLab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        currentTimeLab.text = "00:00"

        totalTimeLab.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        totalTimeLab.textColor = UIColor.eHex("#000000", alpha: 0.6)
        totalTimeLab.text = "00:00"

        playButton.backgroundColor = UIColor.eHex("#3D9AFF", alpha: 0.1)
        playButton.layer.cornerRadius = 18
        playButton.layer.masksToBounds = true
        playButton.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        playButton.setTitleColor(UIColor.eHex("#3D9AFF"), for: .normal)
        playButton.setTitle(R.string.localizable.play(), for: .normal)
        playButton.setImage(R.image.icon_play_without_bg(), for: .normal)
        playButton.imageView?.contentMode = .scaleAspectFit
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)

        view.addSubview(textView)
        view.addSubview(progressBar)
        view.addSubview(currentTimeLab)
        view.addSubview(totalTimeLab)
        view.addSubview(playButton)

        textView.snp.makeConstraints { make in
            make.top.equalTo(navigationView.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(16)
            make.bottom.lessThanOrEqualTo(progressBar.snp.top).offset(-12)
        }

        progressBar.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(16)
            make.height.equalTo(16)
            make.bottom.equalTo(playButton.snp.top).offset(-12)
        }

        currentTimeLab.snp.makeConstraints { make in
            make.left.equalToSuperview().offset(24)
            make.top.equalTo(progressBar.snp.bottom).offset(4)
        }

        totalTimeLab.snp.makeConstraints { make in
            make.right.equalToSuperview().offset(-24)
            make.centerY.equalTo(currentTimeLab)
        }

        playButton.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).offset(-16)
            make.width.equalTo(96)
            make.height.equalTo(36)
        }

        bindViewModel()
        vm.load(sessionId: sessionId)
    }

    private func bindViewModel() {
        vm.segmentsRelay
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] segments in
                self?.textView.setSegments(segments)
            })
            .disposed(by: disposeBag)

        vm.currentSegmentIndexRelay
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] index in
                self?.textView.highlight(index: index)
            })
            .disposed(by: disposeBag)

        vm.isPlayingRelay
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] isPlaying in
                self?.updatePlayButton(isPlaying: isPlaying)
            })
            .disposed(by: disposeBag)

        Observable.combineLatest(vm.currentTimeRelay, vm.totalDurationRelay)
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] current, total in
                guard let self = self else { return }
                self.currentTimeLab.text = Self.formatTime(current)
                self.totalTimeLab.text = Self.formatTime(total)
                let progress = total > 0 ? CGFloat(current / total) : 0
                self.progressBar.setProgress(progress)
                self.textView.scroll(toProgress: progress)
            })
            .disposed(by: disposeBag)

        vm.errorRelay
            .observe(on: MainScheduler.instance)
            .subscribe(onNext: { [weak self] msg in
                self?.view.makeToast(msg)
            })
            .disposed(by: disposeBag)

        progressBar.onSeekBegin = { [weak self] in
            JLLogManager.logLevel(.DEBUG, content: "[SimulPlayback] 开始拖拽进度")
        }
        progressBar.onSeek = { [weak self] progress in
            guard let self = self else { return }
            let total = self.vm.totalDurationRelay.value
            self.vm.seek(to: TimeInterval(progress) * total)
            JLLogManager.logLevel(.DEBUG, content: "[SimulPlayback] 拖拽定位到 \(TimeInterval(progress) * total)s")
        }
    }

    private func updatePlayButton(isPlaying: Bool) {
        if isPlaying {
            playButton.setTitle(R.string.localizable.pause(), for: .normal)
            playButton.setImage(R.image.icon_pause_without_bg(), for: .normal)
        } else {
            playButton.setTitle(R.string.localizable.play(), for: .normal)
            playButton.setImage(R.image.icon_play_without_bg(), for: .normal)
        }
    }

    @objc private func playTapped() {
        vm.togglePlayPause()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        vm.stop()
        vm.cleanup()
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    private static func formatTime(_ time: TimeInterval) -> String {
        let total = max(0, Int(time))
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
