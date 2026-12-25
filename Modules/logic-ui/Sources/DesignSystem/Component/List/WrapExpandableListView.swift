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

public struct WrapExpandableListView<T: Sendable>: View {

  private let header: ListItemData?
  private let items: [ExpandableListItem<T>]
  private let backgroundColor: Color
  private let onItemClick: ((ListItemData) -> Void)?
  private let hideSensitiveContent: Bool
  private let hasHeader: Bool
  private let isExpandable: Bool
  private let isLoading: Bool
  private let expandsWhen: Bool
  private let onExpand: ((String?, CGFloat) -> Void)?

  @State private var height: CGFloat = .zero

  /// With `isExpandable` false the list's own header stays closed, without a chevron (see `ExpandableCardView`).
  ///
  /// `onExpand` runs each time the user opens a header card in the list, once it is laid out (see
  /// `ExpandableCardView`). It passes the opened header's id, `nil` for the list's own header and the header's
  /// `ListItemData.id` for a group inside the list, and the opened card's height. Each group carries its header's id
  /// as its view identity, so a screen can scroll to it. The list measures its height only when `onExpand` is set, so
  /// on other screens it does not take the taps of a control just above it, such as the eye on document details.
  public init(
    header: ListItemData? = nil,
    items: [ExpandableListItem<T>],
    backgroundColor: Color = Theme.shared.color.groupedBackground,
    hideSensitiveContent: Bool,
    hasHeader: Bool = true,
    isExpandable: Bool = true,
    isLoading: Bool = false,
    expandsWhen: Bool = false,
    onItemClick: ((ListItemData) -> Void)? = nil,
    onExpand: ((String?, CGFloat) -> Void)? = nil
  ) {
    self.header = header
    self.items = items
    self.backgroundColor = backgroundColor
    self.hideSensitiveContent = hideSensitiveContent
    self.hasHeader = hasHeader
    self.isExpandable = isExpandable
    self.isLoading = isLoading
    self.expandsWhen = expandsWhen
    self.onItemClick = onItemClick
    self.onExpand = onExpand
  }

  public var body: some View {
    WrapCardView(backgroundColor: backgroundColor) {
      VStack(alignment: .leading) {
        if let header {
          ExpandableCardView(
            backgroundColor: backgroundColor,
            header: header,
            isExpandable: isExpandable,
            isLoading: isLoading,
            expandsWhen: expandsWhen,
            onExpand: onExpand.map { report in { report(nil, height) } }
          ) {
            contentList()
          }
        } else {
          contentList()
        }
      }
      .shimmer(isLoading: isLoading)
    }
    .if(onExpand != nil) {
      $0.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { newHeight in
        height = newHeight
      }
    }
  }

  @ViewBuilder
  private func contentList() -> some View {
    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
      expandableItemView(item)

      if index < items.count - 1 {
        ListDividerView()
      }
    }
  }

  @ViewBuilder
  private func expandableItemView(_ item: ExpandableListItem<T>) -> some View {
    switch item {
    case .single(let singleData):
      WrapListItemView(listItem: singleData.collapsed) {
        onItemClick?(singleData.collapsed)
      }
    case .nested(let nestedData):
      WrapExpandableListView(
        header: nestedData.collapsed,
        items: nestedData.expanded,
        backgroundColor: backgroundColor,
        hideSensitiveContent: hideSensitiveContent,
        onItemClick: onItemClick,
        onExpand: onExpand.map { report in
          { headerId, height in report(headerId ?? nestedData.collapsed.id, height) }
        }
      )
      .id(nestedData.collapsed.id)
    }

  }
}

private struct WrapExpandableListPreviewView: View {
  @State private var expandableItems: [ExpandableListItem] = [
    .single(
      GenericExpandableItem.SingleListItemData(
        collapsed: ListItemData(
          mainContent: .text(.custom("Single 1")),
          trailingContent: .checkbox(
            true,
            true,
            { _ in }
          )
        ),
        domainModel: nil
      )
    ),
    .nested(
      GenericExpandableItem.NestedListItemData(
        collapsed: ListItemData(
          mainContent: .text(.custom("Group 1"))
        ),
        expanded: [
          .single(
            ExpandableListItem.SingleListItemData(
              collapsed: ListItemData(
                mainContent: .text(.custom("Item 1"))
              ),
              domainModel: nil
            )
          ),
          .single(
            GenericExpandableItem.SingleListItemData(
              collapsed: ListItemData(
                mainContent: .text(.custom("Item 2"))
              ),
              domainModel: nil
            )
          )
        ],
        isExpanded: true
      )
    ),
    .single(
      GenericExpandableItem.SingleListItemData(
        collapsed: ListItemData(
          mainContent: .text(.custom("Single 2"))
        ),
        domainModel: nil
      )
    ),
    .nested(
      ExpandableListItem.NestedListItemData(
        collapsed: ListItemData(
          mainContent: .text(.custom("Group 2"))
        ),
        expanded: [
          .single(
            ExpandableListItem.SingleListItemData(
              collapsed: ListItemData(
                mainContent: .text(.custom("Item 1"))
              ),
              domainModel: nil
            )
          ),
          .single(
            ExpandableListItem.SingleListItemData(
              collapsed: ListItemData(
                mainContent: .text(.custom("Item 2"))
              ),
              domainModel: nil
            )
          )
        ],
        isExpanded: false
      )
    )
  ]

  var body: some View {
    WrapExpandableListView(
      header: ListItemData(
        mainContent: .text(.custom("Expandable List")),
        supportingText: .custom("View details")
      ),
      items: expandableItems,
      hideSensitiveContent: false,
      onItemClick: { _ in }
    )
  }
}

#Preview {
  WrapExpandableListPreviewView()
    .padding()
}
