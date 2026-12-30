import Foundation
import UIKit
import Display
import TelegramPresentationData

/// Compact inline countdown pill displayed beside a published message's timestamp
/// when a per-post auto-delete rule is active.
///
/// Color mapping follows Telegram's theme tokens:
/// - `.normal`: `theme.list.itemAccentColor`
/// - `.warning`: system orange (last 2 hours / ~34%)
/// - `.urgent`: `theme.list.itemDestructiveColor` (last 30 minutes / ~10%)
public final class ScheduledAutoDeleteCountdownView: UIView {
    private let trackLayer = CAShapeLayer()
    private let progressLayer = CAShapeLayer()
    private let label = UILabel()
    private var timer: Timer?

    private var record: ScheduledAutoDeleteRecord?
    private var theme: PresentationTheme?
    private var onExpired: ((ScheduledAutoDeleteRecord) -> Void)?
    private var didFireExpiration = false

    private static let height: CGFloat = 24.0
    private static let ringSize: CGFloat = 16.0
    private static let ringLineWidth: CGFloat = 2.0

    public override init(frame: CGRect) {
        super.init(frame: frame)

        self.layer.cornerRadius = Self.height / 2.0
        self.layer.borderWidth = UIScreenPixel

        self.trackLayer.fillColor = UIColor.clear.cgColor
        self.trackLayer.lineWidth = Self.ringLineWidth
        self.layer.addSublayer(self.trackLayer)

        self.progressLayer.fillColor = UIColor.clear.cgColor
        self.progressLayer.lineWidth = Self.ringLineWidth
        self.progressLayer.lineCap = .round
        self.layer.addSublayer(self.progressLayer)

        self.label.font = UIFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        self.label.textAlignment = .left
        self.addSubview(self.label)
    }

    public required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.timer?.invalidate()
    }

    /// Configures the pill for a published post and starts ticking once per second.
    /// `onExpired` is fired once on the main queue when the timer hits zero so the
    /// chat controller can remove the message via Telegram's standard deletion flow.
    public func configure(
        record: ScheduledAutoDeleteRecord,
        theme: PresentationTheme,
        onExpired: @escaping (ScheduledAutoDeleteRecord) -> Void
    ) {
        self.record = record
        self.theme = theme
        self.onExpired = onExpired
        self.didFireExpiration = false

        self.updateDisplay(now: Date().timeIntervalSince1970)
        self.startTimer()
    }

    public func stop() {
        self.timer?.invalidate()
        self.timer = nil
    }

    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        let labelSize = self.label.sizeThatFits(size)
        let width = 4.0 + Self.ringSize + 5.0 + ceil(labelSize.width) + 9.0
        return CGSize(width: width, height: Self.height)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()

        let ringOrigin = CGPoint(
            x: 4.0,
            y: floorToScreenPixels((self.bounds.height - Self.ringSize) / 2.0)
        )
        let ringRect = CGRect(origin: ringOrigin, size: CGSize(width: Self.ringSize, height: Self.ringSize))
        let radius = (Self.ringSize - Self.ringLineWidth) / 2.0
        let center = CGPoint(x: ringRect.midX, y: ringRect.midY)
        let startAngle = -CGFloat.pi / 2.0
        let endAngle = startAngle + 2.0 * CGFloat.pi
        let path = UIBezierPath(arcCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true).cgPath

        self.trackLayer.path = path
        self.progressLayer.path = path

        let labelSize = self.label.sizeThatFits(self.bounds.size)
        self.label.frame = CGRect(
            x: ringRect.maxX + 5.0,
            y: floorToScreenPixels((self.bounds.height - labelSize.height) / 2.0),
            width: ceil(labelSize.width),
            height: ceil(labelSize.height)
        )
    }

    private func startTimer() {
        self.timer?.invalidate()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else {
                return
            }
            self.updateDisplay(now: Date().timeIntervalSince1970)
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func updateDisplay(now: TimeInterval) {
        guard let record = self.record, let theme = self.theme else {
            return
        }

        let remaining = record.remainingSeconds(at: now)
        let progress = ScheduledAutoDeleteConfig.progress(remainingSeconds: remaining, totalSeconds: record.autoDeletePeriod)
        let phase = ScheduledAutoDeleteConfig.phase(remainingSeconds: remaining, totalSeconds: record.autoDeletePeriod)

        let accent: UIColor
        switch phase {
        case .normal:
            accent = theme.list.itemAccentColor
        case .warning:
            accent = UIColor.systemOrange
        case .urgent, .expired:
            accent = theme.list.itemDestructiveColor
        }

        self.backgroundColor = accent.withAlphaComponent(0.12)
        self.layer.borderColor = accent.withAlphaComponent(0.32).cgColor
        self.trackLayer.strokeColor = accent.withAlphaComponent(0.22).cgColor
        self.progressLayer.strokeColor = accent.cgColor
        self.progressLayer.strokeEnd = CGFloat(progress)
        self.label.textColor = accent
        self.label.text = ScheduledAutoDeleteConfig.formatCountdown(remaining)
        self.setNeedsLayout()

        if phase == .expired && !self.didFireExpiration {
            self.didFireExpiration = true
            self.stop()
            self.onExpired?(record)
        }
    }
}
