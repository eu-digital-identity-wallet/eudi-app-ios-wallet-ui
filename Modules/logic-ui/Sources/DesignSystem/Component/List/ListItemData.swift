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
import logic_resources
import logic_business
import Copyable

@Copyable
public struct ListItemData: Identifiable, Sendable, Equatable {

  public enum MainStyle: Sendable, Equatable {
    case plain
    case bold
  }

  @EquatableNoop
  public var id: String

  @EquatableNoop
  public var groupId: String

  public let mainContent: MainContent
  public let mainStyle: MainStyle
  public let overlineText: LocalizableStringKey?
  public let supportingText: LocalizableStringKey?
  public let mainTextColor: Color
  public let supportingTextColor: Color
  public let overlineTextColor: Color
  public let leadingContent: LeadingContent?
  public let isBlur: Bool
  public let isEnable: Bool
  public let trailingContent: TrailingContent?
  /// What the trailing icon tells the user, for VoiceOver, when it is more than the sign that a tap opens something.
  public let trailingAccessibilityLabel: LocalizableStringKey?

  public init(
    id: String = UUID().uuidString,
    groupId: String? = nil,
    mainContent: MainContent,
    mainStyle: MainStyle = .plain,
    overlineText: LocalizableStringKey? = nil,
    supportingText: LocalizableStringKey? = nil,
    mainTextColor: Color = Theme.shared.color.primaryLabel,
    supportingTextColor: Color = Theme.shared.color.secondaryLabel,
    overlineTextColor: Color = Theme.shared.color.secondaryLabel,
    leadingContent: LeadingContent? = nil,
    isBlur: Bool = false,
    isEnable: Bool = true,
    trailingContent: TrailingContent? = nil,
    trailingAccessibilityLabel: LocalizableStringKey? = nil
  ) {
    self.id = id
    self.groupId = groupId ?? id
    self.mainContent = mainContent
    self.mainStyle = mainStyle
    self.overlineText = overlineText
    self.supportingText = supportingText
    self.mainTextColor = mainTextColor
    self.supportingTextColor = supportingTextColor
    self.overlineTextColor = overlineTextColor
    self.leadingContent = leadingContent
    self.trailingContent = trailingContent
    self.trailingAccessibilityLabel = trailingAccessibilityLabel
    self.isBlur = isBlur
    self.isEnable = isEnable
  }
}

public enum LeadingContent: Sendable, Equatable {
  case remoteImage(url: URL? = nil, image: Image? = nil)
  case radioButton(isSelected: Bool)
  /// A checkbox for a choice among several, as `radioButton` is for one. When `isEnabled` is false it is greyed and the
  /// row is not a VoiceOver button; a tap on the row still runs the row's action, so a disabled row passes none.
  case checkbox(isSelected: Bool, isEnabled: Bool)

  public static func == (lhs: LeadingContent, rhs: LeadingContent) -> Bool {
    switch (lhs, rhs) {
    case let (.remoteImage(lUrl, lImage), .remoteImage(rUrl, rImage)):
      return lUrl == rUrl && lImage == rImage
    case let (.radioButton(lIsSelected), .radioButton(rIsSelected)):
      return lIsSelected == rIsSelected
    case let (.checkbox(lIsSelected, lIsEnabled), .checkbox(rIsSelected, rIsEnabled)):
      return lIsSelected == rIsSelected && lIsEnabled == rIsEnabled
    default:
      return false
    }
  }
}

public enum MainContent: Sendable, Equatable {
  case text(LocalizableStringKey)
  case image(Image)

  public var asString: String {
    switch self {
    case .text(let key):
      return key.toString
    case .image:
      return ""
    }
  }

  public static func == (lhs: MainContent, rhs: MainContent) -> Bool {
    switch (lhs, rhs) {
    case let (.text(lKey), .text(rKey)):
      return lKey == rKey
    case let (.image(lURL), .image(rURL)):
      return lURL == rURL
    default:
      return false
    }
  }
}

public enum TrailingContent: Sendable, Equatable {
  case textWithIcon(Image, Color = Theme.shared.color.accent, LocalizableStringKey = .custom(""))
  case icon(Image, Color = Theme.shared.color.accent)
  case checkbox(Bool, Bool, @Sendable (Bool) -> Void)
  case empty

  public static func == (lhs: TrailingContent, rhs: TrailingContent) -> Bool {
    switch (lhs, rhs) {
    case let (.textWithIcon(lImage, lColor, lKey), .textWithIcon(rImage, rColor, rKey)):
      return lImage == rImage && lColor == rColor && lKey == rKey
    case let (.icon(lImage, lColor), .icon(rImage, rColor)):
      return lImage == rImage && lColor == rColor
    case let (.checkbox(lValue, lIsEnabled, _), .checkbox(rValue, rIsEnabled, _)):
      return lValue == rValue && lIsEnabled == rIsEnabled
    case (.empty, .empty):
      return true
    default:
      return false
    }
  }
}

public typealias GenericListItemSection = ListItemSection<Sendable>

@Copyable
public struct ListItemSection<T: Sendable>: Identifiable, Equatable, Routable {

  public let id: String
  public let title: String
  public let listItems: [ExpandableListItem<T>]

  public init(id: String, title: String, listItems: [ExpandableListItem<T>]) {
    self.id = id
    self.title = title
    self.listItems = listItems
  }
}

public typealias GenericExpandableItem = ExpandableListItem<Sendable>

public enum ExpandableListItem<T: Sendable>: Identifiable, Equatable, Sendable {

  case single(SingleListItemData)
  case nested(NestedListItemData)

  public var id: String {
    return switch self {
    case .single(let data):
      data.collapsed.id
    case .nested(let data):
      data.collapsed.id
    }
  }

  public var title: String {
    return switch self {
    case .single(let data):
      if let overlineText = data.collapsed.overlineText {
        overlineText.toString
      } else {
        data.collapsed.mainContent.asString
      }
    case .nested(let data):
      data.collapsed.mainContent.asString
    }
  }

  public var leadingContent: LeadingContent? {
    return switch self {
    case .single(let data):
      data.collapsed.leadingContent
    case .nested(let data):
      data.collapsed.leadingContent
    }
  }

  public var mainText: MainContent {
    return switch self {
    case .single(let data):
      data.collapsed.mainContent
    case .nested(let data):
      data.collapsed.mainContent
    }
  }

  public var overlineText: LocalizableStringKey? {
    return switch self {
    case .single(let data):
      data.collapsed.overlineText
    case .nested(let data):
      data.collapsed.overlineText
    }
  }

  public var domainModel: T? {
    return switch self {
    case .single(let data):
      data.domainModel
    case .nested:
      nil
    }
  }

  @Copyable
  public struct SingleListItemData: Equatable, Sendable {

    public static func == (lhs: ExpandableListItem<T>.SingleListItemData, rhs: ExpandableListItem<T>.SingleListItemData) -> Bool {
      return lhs.collapsed == rhs.collapsed
    }

    public let collapsed: ListItemData
    public let domainModel: T?

    public init(
      collapsed: ListItemData,
      domainModel: T?
    ) {
      self.collapsed = collapsed
      self.domainModel = domainModel
    }
  }

  @Copyable
  public struct NestedListItemData: Equatable, Sendable {

    public let collapsed: ListItemData
    public let expanded: [ExpandableListItem]
    public var isExpanded: Bool

    public init(
      collapsed: ListItemData,
      expanded: [ExpandableListItem],
      isExpanded: Bool
    ) {
      self.collapsed = collapsed
      self.expanded = expanded
      self.isExpanded = isExpanded
    }
  }
}
