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

public struct ExpandableCardView<Content: View>: View {
  private let header: ListItemData
  private let backgroundColor: Color
  private let mainTextVerticalPadding: CGFloat?
  private let isExpandable: Bool
  private let isLoading: Bool
  private let expandsWhen: Bool
  private let onExpand: (() -> Void)?
  private let content: () -> Content

  /// The card opens when it appears with `expandsWhen` true, and again whenever `expandsWhen` becomes true;
  /// the user can still close it. `onExpand` runs each time the user opens the card, once the opening animation
  /// has finished and the content is laid out, so a screen can bring the opened content into view; it does not
  /// run when `expandsWhen` opens the card. With `isExpandable` false there is nothing to open: the card shows only its
  /// header, without the chevron, and does not react to taps.
  public init(
    backgroundColor: Color = Theme.shared.color.groupedBackground,
    header: ListItemData,
    mainTextVerticalPadding: CGFloat? = nil,
    isExpandable: Bool = true,
    isLoading: Bool = false,
    expandsWhen: Bool = false,
    onExpand: (() -> Void)? = nil,
    @ViewBuilder content: @escaping () -> Content
  ) {
    self.header = header
    self.backgroundColor = backgroundColor
    self.mainTextVerticalPadding = mainTextVerticalPadding
    self.isExpandable = isExpandable
    self.isLoading = isLoading
    self.expandsWhen = expandsWhen
    self.onExpand = onExpand
    self.content = content
    self._isExpanded = State(initialValue: expandsWhen)
  }

  @State private var isExpanded: Bool

  public var body: some View {
    VStack(spacing: .zero) {
      WrapCardView(
        backgroundColor: backgroundColor
      ) {
        VStack(spacing: .zero) {
          WrapListItemView(
            listItem: .init(
              mainContent: header.mainContent,
              mainStyle: .bold,
              supportingText: header.supportingText,
              supportingTextColor: header.supportingTextColor,
              leadingContent: header.leadingContent,
              trailingContent: isExpandable
              ? .icon(isExpanded ? Theme.shared.image.chevronUp : Theme.shared.image.chevronDown)
              : nil
            ),
            mainTextVerticalPadding: mainTextVerticalPadding
          ) {
            toggle()
          }
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(headerAccessibilityLabel)
          .if(isExpandable) {
            $0
              .accessibilityAddTraits(.isButton)
              .accessibilityAction {
                toggle()
              }
          }
          .ifLet(headerAccessibilityValue) {
            $0.accessibilityValue(Text($1))
          }

          if isExpandable, isExpanded {
            content()
          }
        }
      }
      .shimmer(isLoading: isLoading)
    }
    .onChange(of: expandsWhen) { _, shouldExpand in
      if shouldExpand {
        isExpanded = true
      }
    }
  }

  /// Opens or closes the card on a tap on its header or VoiceOver's activation; nothing happens while it loads or when
  /// it is not expandable.
  private func toggle() {
    if isExpandable, !isLoading {
      let isOpening = !isExpanded
      withAnimation {
        isExpanded.toggle()
      } completion: {
        if isOpening, isExpanded {
          onExpand?()
        }
      }
    }
  }
}

extension ExpandableCardView {

  /// The header as VoiceOver reads it, one button: its title and supporting text ("View details"), without the
  /// chevron.
  var headerAccessibilityLabel: String {
    var parts: [String] = []
    if case .text(let title) = header.mainContent {
      parts.append(title.toString)
    }
    if let supportingText = header.supportingText {
      parts.append(supportingText.toString)
    }
    return parts.joined(separator: ", ")
  }

  /// What VoiceOver reads after the header: whether the card is open; nil for a card that does not open.
  var headerAccessibilityValue: LocalizableStringKey? {
    guard isExpandable else {
      return nil
    }
    return isExpanded ? .expandedDescription : .collapsedDescription
  }
}
