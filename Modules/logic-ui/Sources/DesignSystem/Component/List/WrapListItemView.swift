/*
 * Copyright (c) 2026 European Commission
 *
 * Licensed under the EUPL, Version 1.2 or - as soon they will be approved by the European
 * Commission - subsequent versions of the EUPL (the "Licence"); You may not use this work
 * except in compliance with the Licence.
 *
 * You may obtain a copy of the Licence at:
 * https://joinup.ec.europa.eu/software/page/eupl
 *
 * Unless required by applicable law or agreed to in writing, software distributed under
 * the Licence is distributed on an "AS IS" basis, WITHOUT WARRANTIES OR CONDITIONS OF
 * ANY KIND, either express or implied. See the Licence for the specific language
 * governing permissions and limitations under the Licence.
 */
import SwiftUI
import logic_resources

/// The traits VoiceOver gives a row that shows a choice: a button while the user can change it, and selected while
/// it is chosen.
struct RowSelection: Equatable {
  let isSelected: Bool
  let canChange: Bool

  var traits: AccessibilityTraits {
    var traits: AccessibilityTraits = canChange ? .isButton : []
    if isSelected {
      traits.formUnion(.isSelected)
    }
    return traits
  }
}

public struct WrapListItemView: View {
  public enum ClickableArea {
    case entireRow
    case trailingContent
  }

  private let listItem: ListItemData
  private let locator: LocatorType?
  private let action: (() -> Void)?
  private let mainTextVerticalPadding: CGFloat?
  private let minHeight: Bool
  private let clickableArea: ClickableArea
  private let isLoading: Bool

  private var overlineText: LocalizableStringKey? {
    guard
      let text = listItem.overlineText,
        !text.toString.isEmpty
    else {
      return nil
    }
    return text
  }

  public init(
    listItem: ListItemData,
    locator: LocatorType? = nil,
    mainTextVerticalPadding: CGFloat? = nil,
    minHeight: Bool = true,
    clickableArea: ClickableArea = .entireRow,
    isLoading: Bool = false,
    action: (() -> Void)? = nil
  ) {
    self.listItem = listItem
    self.locator = locator
    self.mainTextVerticalPadding = mainTextVerticalPadding
    self.minHeight = minHeight
    self.clickableArea = clickableArea
    self.isLoading = isLoading
    self.action = action
  }

  public var body: some View {
    HStack(alignment: .center, spacing: SPACING_MEDIUM) {

      if let leadingContent = listItem.leadingContent {
        switch leadingContent {
        case .remoteImage(let url, let image):
          if let url {
            RemoteImageView(
              url: url,
              icon: image,
              width: Theme.shared.dimension.remoteImageIconSize,
              height: Theme.shared.dimension.remoteImageIconSize
            )
            .if(listItem.isBlur) {
              $0
                .blur(radius: 4, opaque: false)
                .accessibilityHidden(true)
            }
          } else if let image {
            image
              .resizable().scaledToFit()
              .frame(
                width: Theme.shared.dimension.remoteImageIconSize,
                height: Theme.shared.dimension.remoteImageIconSize
              )
              .if(listItem.isBlur) {
                $0
                  .blur(radius: 4, opaque: false)
                  .accessibilityHidden(true)
              }
          }
        case .radioButton(let isSelected):
          (isSelected ? Theme.shared.image.radioButtonSelected : Theme.shared.image.radioButtonUnselected)
            .foregroundColor(
              isSelected ? Theme.shared.color.accent : Theme.shared.color.secondaryLabel
            )
            .accessibilityHidden(true)
        case .checkbox(isSelected: let isSelected, isEnabled: let isEnabled):
          WrapCheckboxView(checkboxData: checkboxData(isEnabled: isEnabled, isChecked: isSelected))
            .accessibilityHidden(true)
        }
      }

      VStack(alignment: .leading, spacing: SPACING_EXTRA_SMALL) {
        if let overlineText = overlineText {
          Text(overlineText)
            .typography(Theme.shared.font.bodySmall)
            .foregroundStyle(listItem.overlineTextColor)
            .lineLimit(nil)
            .multilineTextAlignment(.leading)
            .truncationMode(.tail)
        }

        HStack(spacing: SPACING_SMALL) {
          switch listItem.mainContent {
          case .text(let mainText):
            Text(mainText)
              .typography(Theme.shared.font.headlineMedium)
              .foregroundStyle(listItem.mainTextColor)
              .fontWeight(listItem.mainStyle == .plain ? .medium : .bold)
              .lineLimit(nil)
              .multilineTextAlignment(.leading)
              .truncationMode(.tail)
              .if(listItem.isBlur) {
                $0.blur(radius: 4, opaque: false)
              }
              .ifLet(blurredMainContentAccessibilityLabel) {
                $0.accessibilityLabel(Text($1))
              }
              .ifLet(blurredPictureAccessibilityValue) {
                $0.accessibilityValue(Text($1))
              }
          case .image(let image):
            image
              .resizable().scaledToFit()
              .frame(height: Theme.shared.dimension.remoteImageIconSize)
              .if(listItem.isBlur) {
                $0.blur(radius: 4, opaque: false)
              }
              .ifLet(blurredMainContentAccessibilityLabel) {
                $0.accessibilityLabel(Text($1))
              }
              .padding(.top, SPACING_EXTRA_SMALL)
          }

          Spacer()

          if let trailingContent = listItem.trailingContent {
            switch trailingContent {
            case .textWithIcon(let image, let color, let text):
              HStack(spacing: SPACING_SMALL) {
                Text(text)
                  .font(Theme.shared.font.bodySmall.font)
                  .foregroundColor(Theme.shared.color.secondaryLabel)
                  .lineLimit(1)
                  .multilineTextAlignment(.trailing)
                  .gone(if: text.toString.isEmpty)
                trailingIcon(image, color: color)
              }
              .frame(alignment: .trailing)
              case .empty, .checkbox, .icon:
                EmptyView()
            }
          }
        }

        if let supportingText = listItem.supportingText {
          Text(supportingText)
            .typography(Theme.shared.font.headlineSmall)
            .font(Theme.shared.font.bodyMedium.font)
            .foregroundStyle(listItem.supportingTextColor)
            .lineLimit(nil)
            .multilineTextAlignment(.leading)
            .truncationMode(.tail)
        }
      }
      .layoutPriority(1)
      .frame(maxWidth: .infinity, alignment: .leading)

      if let trailingContent = listItem.trailingContent {
        switch trailingContent {
        case .icon(let image, let color):
          trailingIcon(image, color: color)
        case .checkbox(let enabled, let isChecked, _):
          WrapCheckboxView(checkboxData: checkboxData(isEnabled: enabled, isChecked: isChecked))
            .accessibilityHidden(true)
        case .empty, .textWithIcon:
          EmptyView()
        }
      }
    }
    .ifLet(locator) { view, locator in
      view
        .combineChilrenAccessibility(
          locator: locator
        )
    }
    .if(isButton && locator == nil) {
      $0
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
    .ifLet(selection) { view, selection in
      view
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selection.traits)
        .if(selection.canChange) {
          $0.accessibilityAction {
            performSelection()
          }
        }
    }
    .contentShape(Rectangle())
    .onTapGesture {
      if clickableArea == .entireRow {
        action?()
      }
    }
    .padding(.all, mainTextVerticalPadding != nil ? mainTextVerticalPadding : SPACING_MEDIUM)
    .if(minHeight) {
      $0.frame(minHeight: 80, alignment: .leading)
    }
    .disabled(self.isLoading)
    .shimmer(isLoading: self.isLoading)
  }

  private func trailingIcon(_ image: Image, color: Color) -> some View {
    image
      .renderingMode(.template)
      .resizable().scaledToFit()
      .frame(width: 16, height: 16)
      .foregroundColor(color)
      .ifLet(listItem.trailingAccessibilityLabel) {
        $0.accessibilityLabel(Text($1))
      }
      .accessibilityHidden(isButton && listItem.trailingAccessibilityLabel == nil)
  }
}

extension WrapListItemView {

  /// Whether VoiceOver reads the row as one button: it ends with an icon, the sign that a tap opens something, and the
  /// whole row is tappable. The icon is then read only if the item says what it tells the user.
  var isButton: Bool {
    switch listItem.trailingContent {
    case .icon, .textWithIcon:
      clickableArea == .entireRow && action != nil
    case .checkbox, .empty, nil:
      false
    }
  }

  /// What VoiceOver reads in place of the blurred main content, so that it does not say what the screen hides; nil when
  /// it reads the main content itself.
  var blurredMainContentAccessibilityLabel: LocalizableStringKey? {
    listItem.isBlur && !isMainContentPictureName ? .hiddenValueDescription : nil
  }

  /// What VoiceOver reads after the name of a blurred leading picture, as it skips the picture itself; nil for any other
  /// row.
  var blurredPictureAccessibilityValue: LocalizableStringKey? {
    listItem.isBlur && isMainContentPictureName ? .hiddenValueDescription : nil
  }

  /// Whether the main content is only the name of the leading picture, as in the row of a portrait.
  private var isMainContentPictureName: Bool {
    if case .remoteImage = listItem.leadingContent, case .text = listItem.mainContent {
      return true
    }
    return false
  }

  /// The choice the row shows, for VoiceOver: a trailing checkbox, or a leading radio button or checkbox (the trailing
  /// checkbox wins if both); nil for any other row, which keeps its own accessibility. The user can change it when it
  /// is enabled and something runs on a tap: the checkbox's toggle, or the row's action when the whole row is tappable.
  var selection: RowSelection? {
    if case .checkbox(let isEnabled, let isChecked, _) = listItem.trailingContent {
      let isTappable = clickableArea == .trailingContent || action != nil
      return RowSelection(isSelected: isChecked, canChange: isEnabled && isTappable)
    }
    if case .radioButton(let isSelected) = listItem.leadingContent {
      return RowSelection(isSelected: isSelected, canChange: clickableArea == .entireRow && action != nil)
    }
    if case .checkbox(isSelected: let isSelected, isEnabled: let isEnabled) = listItem.leadingContent {
      return RowSelection(isSelected: isSelected, canChange: isEnabled && clickableArea == .entireRow && action != nil)
    }
    return nil
  }

  /// What a tap on a choice row does: the checkbox's own toggle when only the control is tappable, otherwise the
  /// row's action. The checkbox and VoiceOver's activation both call it.
  func performSelection() {
    if clickableArea == .trailingContent, case .checkbox(_, let isChecked, let onToggle) = listItem.trailingContent {
      onToggle(!isChecked)
    } else {
      action?()
    }
  }

  /// The data of the row's checkbox, whose change does what a tap on the row's control does.
  func checkboxData(isEnabled: Bool, isChecked: Bool) -> CheckboxData {
    CheckboxData(
      isChecked: isChecked,
      enabled: isEnabled,
      onCheckedChange: { _ in
        performSelection()
      }
    )
  }
}

#Preview {
  VStack(spacing: 16) {
    WrapCardView {
      WrapListItemView(
        listItem: .init(
          mainContent: .text(.custom("Main Text")),
          overlineText: .custom("Overline Text"),
          supportingText: .custom("Valid until: 22 March 2030"),
          leadingContent: .remoteImage(image: Image(systemName: "star")),
          trailingContent: .icon(Image(systemName: "chevron.right"))
        ),
        action: {}
      )
    }

    WrapCardView {
      WrapListItemView(
        listItem: .init(
          mainContent: .text(.custom("Another Item")),
          overlineText: nil,
          supportingText: .custom("Additional Info"),
          leadingContent: nil
        )
      )
    }

    WrapCardView {
      WrapListItemView(
        listItem: .init(
          mainContent: .text(.custom("Another Item")),
          overlineText: nil,
          supportingText: .custom("Additional Info"),
          leadingContent: .remoteImage(image: Image(systemName: "heart"))
        )
      )
    }

    WrapCardView {
      WrapListItemView(
        listItem: .init(
          mainContent: .text(.custom("Another Item")),
          overlineText: .custom("Overline Texr"),
          supportingText: .custom("Additional Info"),
          overlineTextColor: Theme.shared.color.red,
          leadingContent: .remoteImage(image: Image(systemName: "heart"))
        )
      )
    }

    WrapCardView {
      WrapListItemView(
        listItem: .init(
          mainContent: .text(.custom("Main Text")),
          overlineText: .custom("Overline Text"),
          supportingText: .custom("Valid until: 22 March 2030"),
          leadingContent: .remoteImage(image: Image(systemName: "star")),
          trailingContent: .checkbox(true, true) { _ in }
        ),
        action: { }
      )
    }

    WrapCardView {
      WrapListItemView(
        listItem: .init(
          mainContent: .text(.custom("Another Item")),
          trailingContent: .icon(Image(systemName: "plus"))
        )
      )
    }

    WrapCardView {
      WrapListItemView(
        listItem: .init(
          mainContent: .text(.custom("Another Item")),
          trailingContent: .textWithIcon(
            Image(systemName: "plus"),
            Color.blue,
            LocalizableStringKey.custom("Signing")
          )
        )
      )
    }
  }
  .padding()
}
