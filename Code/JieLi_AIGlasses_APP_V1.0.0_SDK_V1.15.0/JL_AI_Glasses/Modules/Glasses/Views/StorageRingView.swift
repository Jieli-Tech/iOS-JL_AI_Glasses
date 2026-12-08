import UIKit

final class StorageRingView: BaseView {
    private static let ringLineWidth: CGFloat = 20
    private static let trackColor = UIColor.eHex("#EBECF1")
    private static let gradientStartColor = UIColor.eHex("#3D9AFF").cgColor
    private static let gradientEndColor = UIColor.eHex("#1AD0FF").cgColor

    private let percentageLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "Avenir-Heavy", size: 50)
            ?? UIFont.systemFont(ofSize: 50, weight: .heavy)
        label.textColor = .eHex("#000000", alpha: 0.6)
        label.textAlignment = .center
        return label
    }()

    private let percentSignLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Semibold", size: 20)
            ?? UIFont.systemFont(ofSize: 20, weight: .semibold)
        label.textColor = .eHex("#000000", alpha: 0.6)
        label.text = "%"
        return label
    }()

    private let usageLabel: UILabel = {
        let label = UILabel()
        label.font = UIFont(name: "PingFangSC-Medium", size: 13)
            ?? UIFont.systemFont(ofSize: 13, weight: .medium)
        label.textColor = .eHex("#000000", alpha: 0.5)
        label.textAlignment = .center
        return label
    }()

    private let trackLayer = CAShapeLayer()
    private let progressLayer = CAShapeLayer()
    private let gradientLayer = CAGradientLayer()
    private var progressValue: CGFloat = 0

    override func initUI() {
        super.initUI()
        backgroundColor = .clear
        addSubview(percentageLabel)
        addSubview(percentSignLabel)
        addSubview(usageLabel)
        layer.addSublayer(gradientLayer)
        gradientLayer.mask = progressLayer
        layer.addSublayer(trackLayer)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = min(bounds.width, bounds.height)
        let lineWidth = StorageRingView.ringLineWidth
        let radius = (size - lineWidth) / 2.0
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let startAngle: CGFloat = -(.pi / 2)
        let endAngle: CGFloat = startAngle + 2 * .pi
        let ringPath = UIBezierPath(
            arcCenter: center,
            radius: radius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: true
        )
        trackLayer.path = ringPath.cgPath
        trackLayer.strokeColor = StorageRingView.trackColor.cgColor
        trackLayer.fillColor = UIColor.clear.cgColor
        trackLayer.lineWidth = lineWidth
        trackLayer.frame = bounds
        progressLayer.path = ringPath.cgPath
        progressLayer.strokeColor = UIColor.black.cgColor
        progressLayer.fillColor = UIColor.clear.cgColor
        progressLayer.lineWidth = lineWidth
        progressLayer.lineCap = .round
        progressLayer.strokeEnd = progressValue
        progressLayer.frame = bounds
        gradientLayer.frame = bounds
        gradientLayer.colors = [
            StorageRingView.gradientStartColor,
            StorageRingView.gradientEndColor
        ]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0)
        gradientLayer.endPoint = CGPoint(x: 1, y: 1)
        layoutTextLabels()
    }

    func configure(percentage: CGFloat, usageText: String) {
        progressValue = max(0, min(1, percentage))
        let displayPercent = min(99, max(1, Int(round(percentage * 100))))
        percentageLabel.text = "\(displayPercent)"
        usageLabel.text = usageText
        progressLayer.strokeEnd = progressValue
        layoutTextLabels()
        setNeedsLayout()
    }

    func animateProgress(to percentage: CGFloat, duration: TimeInterval = 0.8) {
        progressValue = max(0, min(1, percentage))
        let displayPercent = min(99, max(1, Int(round(percentage * 100))))
        percentageLabel.text = "\(displayPercent)"
        let anim = CABasicAnimation(keyPath: "strokeEnd")
        anim.fromValue = progressLayer.presentation()?.strokeEnd ?? 0
        anim.toValue = progressValue
        anim.duration = duration
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        anim.fillMode = .forwards
        anim.isRemovedOnCompletion = false
        progressLayer.removeAnimation(forKey: "progress")
        progressLayer.add(anim, forKey: "progress")
        progressLayer.strokeEnd = progressValue
    }

    private func layoutTextLabels() {
        let centerX = bounds.midX
        let centerY = bounds.midY
        percentageLabel.sizeToFit()
        percentSignLabel.sizeToFit()
        usageLabel.sizeToFit()
        let percentWidth = percentageLabel.bounds.width
        let signWidth = percentSignLabel.bounds.width
        let totalWidth = percentWidth + signWidth
        percentageLabel.frame = CGRect(
            x: centerX - totalWidth / 2,
            y: centerY - percentageLabel.bounds.height / 2 - 6,
            width: percentWidth,
            height: percentageLabel.bounds.height
        )
        percentSignLabel.frame = CGRect(
            x: percentageLabel.frame.maxX,
            y: percentageLabel.frame.minY
                + percentageLabel.bounds.height
                - percentSignLabel.bounds.height
                - 4,
            width: signWidth,
            height: percentSignLabel.bounds.height
        )
        usageLabel.frame = CGRect(
            x: centerX - usageLabel.bounds.width / 2,
            y: percentageLabel.frame.maxY + 4,
            width: usageLabel.bounds.width,
            height: usageLabel.bounds.height
        )
    }
}
