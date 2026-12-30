import Foundation
import UIKit
import Display
import ComponentFlow
import TelegramPresentationData
import ButtonComponent
import PlainButtonComponent

/// Native 3-wheel picker (Days / Hours / Minutes) displayed when the user selects
/// "Custom..." from the Auto-Delete menu inside the Schedule Message sheet.
public final class ScheduledAutoDeleteCustomPickerComponent: Component {
    public let theme: PresentationTheme
    public let titleText: String
    public let descriptionText: String
    public let backText: String
    public let applyText: String
    public let initialDuration: Int32
    public let onBack: () -> Void
    public let onSelect: (Int32) -> Void

    public init(
        theme: PresentationTheme,
        titleText: String,
        descriptionText: String,
        backText: String,
        applyText: String,
        initialDuration: Int32,
        onBack: @escaping () -> Void,
        onSelect: @escaping (Int32) -> Void
    ) {
        self.theme = theme
        self.titleText = titleText
        self.descriptionText = descriptionText
        self.backText = backText
        self.applyText = applyText
        self.initialDuration = initialDuration
        self.onBack = onBack
        self.onSelect = onSelect
    }

    public static func == (lhs: ScheduledAutoDeleteCustomPickerComponent, rhs: ScheduledAutoDeleteCustomPickerComponent) -> Bool {
        if lhs.theme !== rhs.theme {
            return false
        }
        if lhs.titleText != rhs.titleText {
            return false
        }
        if lhs.descriptionText != rhs.descriptionText {
            return false
        }
        if lhs.backText != rhs.backText {
            return false
        }
        if lhs.applyText != rhs.applyText {
            return false
        }
        if lhs.initialDuration != rhs.initialDuration {
            return false
        }
        return true
    }

    public final class View: UIView, UIPickerViewDataSource, UIPickerViewDelegate {
        private let backButton = ComponentView<Empty>()
        private let titleLabel = ComponentView<Empty>()
        private let descriptionLabel = UILabel()
        private let picker = UIPickerView()
        private let applyButton = ComponentView<Empty>()

        private var component: ScheduledAutoDeleteCustomPickerComponent?
        private var hasAppliedInitialSelection = false

        private let dayValues = Array(0...30)
        private let hourValues = Array(0...23)
        private let minuteValues = Array(0...59)

        public override init(frame: CGRect) {
            super.init(frame: frame)

            self.descriptionLabel.numberOfLines = 0
            self.descriptionLabel.textAlignment = .center
            self.descriptionLabel.font = Font.regular(14.0)
            self.addSubview(self.descriptionLabel)

            self.picker.dataSource = self
            self.picker.delegate = self
            self.addSubview(self.picker)
        }

        public required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        public func numberOfComponents(in pickerView: UIPickerView) -> Int {
            return 3
        }

        public func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
            switch component {
            case 0:
                return self.dayValues.count
            case 1:
                return self.hourValues.count
            default:
                return self.minuteValues.count
            }
        }

        public func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? {
            switch component {
            case 0:
                return "\(self.dayValues[row])d"
            case 1:
                return "\(self.hourValues[row])h"
            default:
                return "\(self.minuteValues[row])m"
            }
        }

        public func pickerView(_ pickerView: UIPickerView, attributedTitleForRow row: Int, forComponent component: Int) -> NSAttributedString? {
            guard let text = self.pickerView(pickerView, titleForRow: row, forComponent: component) else {
                return nil
            }
            let color = self.component?.theme.actionSheet.primaryTextColor ?? .label
            return NSAttributedString(
                string: text,
                attributes: [
                    .foregroundColor: color,
                    .font: UIFont.monospacedDigitSystemFont(ofSize: 20.0, weight: .medium)
                ]
            )
        }

        private func currentDurationSeconds() -> Int32 {
            let days = self.dayValues[self.picker.selectedRow(inComponent: 0)]
            let hours = self.hourValues[self.picker.selectedRow(inComponent: 1)]
            let minutes = self.minuteValues[self.picker.selectedRow(inComponent: 2)]
            return ScheduledAutoDeleteConfig.customDuration(days: days, hours: hours, minutes: minutes)
        }

        func update(
            component: ScheduledAutoDeleteCustomPickerComponent,
            availableSize: CGSize,
            state: EmptyComponentState,
            environment: Environment<Empty>,
            transition: ComponentTransition
        ) -> CGSize {
            self.component = component
            self.backgroundColor = component.theme.actionSheet.opaqueItemBackgroundColor

            if !self.hasAppliedInitialSelection {
                self.hasAppliedInitialSelection = true
                let parts = ScheduledAutoDeleteConfig.components(from: component.initialDuration)
                self.picker.selectRow(parts.days, inComponent: 0, animated: false)
                self.picker.selectRow(parts.hours, inComponent: 1, animated: false)
                self.picker.selectRow(parts.minutes, inComponent: 2, animated: false)
            }

            let sideInset: CGFloat = 22.0
            let topInset: CGFloat = 22.0

            let backSize = self.backButton.update(
                transition: transition,
                component: AnyComponent(
                    PlainButtonComponent(
                        content: AnyComponent(
                            Text(
                                text: component.backText,
                                font: Font.semibold(16.0),
                                color: component.theme.list.itemAccentColor
                            )
                        ),
                        action: { [weak self] in
                            self?.component?.onBack()
                        }
                    )
                ),
                environment: {},
                containerSize: availableSize
            )
            let backFrame = CGRect(origin: CGPoint(x: sideInset, y: topInset + 4.0), size: backSize)
            if let backView = self.backButton.view {
                if backView.superview == nil {
                    self.addSubview(backView)
                }
                transition.setFrame(view: backView, frame: backFrame)
            }

            let titleSize = self.titleLabel.update(
                transition: transition,
                component: AnyComponent(
                    Text(
                        text: component.titleText,
                        font: Font.semibold(17.0),
                        color: component.theme.actionSheet.primaryTextColor
                    )
                ),
                environment: {},
                containerSize: CGSize(width: availableSize.width - 140.0, height: 32.0)
            )
            let titleFrame = CGRect(
                origin: CGPoint(
                    x: floorToScreenPixels((availableSize.width - titleSize.width) / 2.0),
                    y: topInset + 4.0
                ),
                size: titleSize
            )
            if let titleView = self.titleLabel.view {
                if titleView.superview == nil {
                    self.addSubview(titleView)
                }
                transition.setFrame(view: titleView, frame: titleFrame)
            }

            self.descriptionLabel.text = component.descriptionText
            self.descriptionLabel.textColor = component.theme.actionSheet.secondaryTextColor
            let descSize = self.descriptionLabel.sizeThatFits(CGSize(width: availableSize.width - sideInset * 2.0, height: 120.0))
            let descFrame = CGRect(
                x: sideInset,
                y: max(backFrame.maxY, titleFrame.maxY) + 18.0,
                width: availableSize.width - sideInset * 2.0,
                height: ceil(descSize.height)
            )
            transition.setFrame(view: self.descriptionLabel, frame: descFrame)

            let pickerHeight: CGFloat = 216.0
            let pickerFrame = CGRect(
                x: sideInset,
                y: descFrame.maxY + 12.0,
                width: availableSize.width - sideInset * 2.0,
                height: pickerHeight
            )
            transition.setFrame(view: self.picker, frame: pickerFrame)

            let applySize = self.applyButton.update(
                transition: transition,
                component: AnyComponent(
                    ButtonComponent(
                        background: ButtonComponent.Background(
                            style: .glass,
                            color: component.theme.list.itemCheckColors.fillColor,
                            foreground: component.theme.list.itemCheckColors.foregroundColor,
                            pressedColor: component.theme.list.itemCheckColors.fillColor.withMultipliedAlpha(0.8)
                        ),
                        content: AnyComponentWithIdentity(
                            id: AnyHashable(0 as Int),
                            component: AnyComponent(
                                Text(
                                    text: component.applyText,
                                    font: Font.semibold(17.0),
                                    color: component.theme.list.itemCheckColors.foregroundColor
                                )
                            )
                        ),
                        isEnabled: true,
                        displaysProgress: false,
                        action: { [weak self] in
                            guard let self else {
                                return
                            }
                            self.component?.onSelect(self.currentDurationSeconds())
                        }
                    )
                ),
                environment: {},
                containerSize: CGSize(width: availableSize.width - sideInset * 2.0, height: 52.0)
            )
            let applyFrame = CGRect(
                origin: CGPoint(x: sideInset, y: availableSize.height - applySize.height - 20.0),
                size: applySize
            )
            if let applyView = self.applyButton.view {
                if applyView.superview == nil {
                    self.addSubview(applyView)
                }
                transition.setFrame(view: applyView, frame: applyFrame)
            }

            return availableSize
        }
    }

    public func makeView() -> View {
        return View(frame: .zero)
    }

    public func update(
        view: View,
        availableSize: CGSize,
        state: EmptyComponentState,
        environment: Environment<Empty>,
        transition: ComponentTransition
    ) -> CGSize {
        return view.update(
            component: self,
            availableSize: availableSize,
            state: state,
            environment: environment,
            transition: transition
        )
    }
}
