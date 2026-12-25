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

public extension ToolBarContent {
  struct Action: Identifiable {
    public let id = UUID()
    public let title: LocalizableStringKey?
    public let accessibilityLocator: LocatorType
    /// The spoken name of an action whose icon does not say what it does; without one, the name of the icon is read.
    public let accessibilityLabel: LocalizableStringKey?
    public let image: Image?
    /// Whether the icon has a dot, the sign that what it opens is in use, such as a filter; VoiceOver reads it as
    /// "Active".
    public let hasIndicator: Bool?
    public let disabled: Bool
    public let tintColor: Color?
    public let isBorderedProminent: Bool
    public let callback: (() -> Void)?

    /// What VoiceOver reads for the dot; nil without one.
    var accessibilityValue: LocalizableStringKey? {
      hasIndicator == true ? .activeDescription : nil
    }

    public init(
      title: LocalizableStringKey? = nil,
      image: Image? = nil,
      accessibilityLocator: LocatorType,
      accessibilityLabel: LocalizableStringKey? = nil,
      hasIndicator: Bool? = nil,
      disabled: Bool = false,
      tintColor: Color? = nil,
      isBorderedProminent: Bool = false,
      callback: (() -> Void)? = nil
    ) {
      self.title = title
      self.accessibilityLocator = accessibilityLocator
      self.accessibilityLabel = accessibilityLabel
      self.image = image
      self.hasIndicator = hasIndicator
      self.disabled = disabled
      self.tintColor = tintColor
      self.isBorderedProminent = isBorderedProminent
      self.callback = callback
    }
  }
}

public struct ToolBarContent: ToolbarContent {

  private let trailingActions: [Action]?
  private let leadingActions: [Action]?

  public init(
    trailingActions: [Action]? = nil,
    leadingActions: [Action]? = nil
  ) {
    self.trailingActions = trailingActions
    self.leadingActions = leadingActions
  }

  public var body: some ToolbarContent {
    if let leadingActions {
      ToolbarItemGroup(placement: .topBarLeading) {
        ForEach(leadingActions, id: \.id) { action in
          ActionView(
            action: action,
            disabled: action.disabled
          )
        }
      }
    }
    if let trailingActions {
      ToolbarItemGroup(placement: .topBarTrailing) {
        ForEach(trailingActions, id: \.id) { action in
          ActionView(
            action: action,
            disabled: action.disabled
          )
        }
      }
    }
  }
}

private struct ActionView: View {
  let action: ToolBarContent.Action
  let disabled: Bool

  init(action: ToolBarContent.Action, disabled: Bool) {
    self.action = action
    self.disabled = disabled
  }

  var body: some View {
    Group {
      if let callback = action.callback {
        Button(action: callback) {
          content
        }
        .if(action.isBorderedProminent) { view in
          view.buttonStyle(.borderedProminent)
        }
        .tint(
          action.isBorderedProminent
            ? (action.tintColor ?? Theme.shared.color.accent)
            : action.tintColor
        )
        .disabled(disabled)
        .accessibilityLocator(
          action.accessibilityLocator,
          label: action.accessibilityLabel?.toString
        )
        .ifLet(action.accessibilityValue) {
          $0.accessibilityValue(Text($1))
        }
      } else {
        content
          .accessibilityElement(children: .combine)
          .accessibilityLocator(
            action.accessibilityLocator,
            label: action.accessibilityLabel?.toString
          )
      }
    }
  }

  @ViewBuilder
  private var content: some View {
    if let title = action.title {
      Text(title)
    }
    if let image = action.image {
      image
        .overlay(alignment: .topTrailing) {
          if let hasIndicator = action.hasIndicator, hasIndicator {
            Circle()
              .foregroundStyle(Theme.shared.color.accent)
              .frame(width: 10)
              .offset(x: 2, y: 2)
          }
        }
    }
  }
}

#Preview {
  NavigationStack {
    Text("Hello, World!")
      .toolbar {
        ToolBarContent(
          trailingActions: [
            .init(
              title: .custom("State"),
              accessibilityLocator: ToolbarLocators.chevronLeft,
              disabled: false,
              callback: {}
            ),
            .init(
              title: .custom("Proceed"),
              accessibilityLocator: ToolbarLocators.chevronLeft,
              disabled: false,
              callback: {}
            )
          ],
          leadingActions: [
            .init(
              image: Image(systemName: "plus"),
              accessibilityLocator: ToolbarLocators.chevronLeft,
              disabled: false,
              callback: {}
            )
          ]
        )
      }
  }
}
