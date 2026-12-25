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
import XCTest
import SwiftUI
@testable import logic_ui
@testable import logic_test

final class TestExpandableCardView: EudiTest {

  @MainActor
  func testHeaderAccessibilityLabel_WhenTheHeaderHasATitleAndDetails_ThenReadsBothWithoutTheChevron() {
    // Given
    let card = ExpandableCardView(
      header: ListItemData(
        mainContent: .text(.custom("PID (MSO Mdoc)")),
        supportingText: .custom("View details")
      )
    ) {
      EmptyView()
    }

    // When
    let label = card.headerAccessibilityLabel

    // Then
    XCTAssertEqual(label, "PID (MSO Mdoc), View details")
  }

  @MainActor
  func testHeaderAccessibilityLabel_WhenTheHeaderHasOnlyATitle_ThenReadsTheTitle() {
    // Given
    let card = ExpandableCardView(
      header: ListItemData(mainContent: .text(.custom("Issuer")))
    ) {
      EmptyView()
    }

    // When
    let label = card.headerAccessibilityLabel

    // Then
    XCTAssertEqual(label, "Issuer")
  }

  @MainActor
  func testHeaderAccessibilityValue_WhenTheCardIsClosed_ThenReadsCollapsed() {
    // Given
    let card = ExpandableCardView(
      header: ListItemData(mainContent: .text(.custom("Issuer")))
    ) {
      EmptyView()
    }

    // When
    let value = card.headerAccessibilityValue

    // Then
    XCTAssertEqual(value?.toString, "Collapsed")
  }

  @MainActor
  func testHeaderAccessibilityValue_WhenTheCardIsOpen_ThenReadsExpanded() {
    // Given
    let card = ExpandableCardView(
      header: ListItemData(mainContent: .text(.custom("Issuer"))),
      expandsWhen: true
    ) {
      EmptyView()
    }

    // When
    let value = card.headerAccessibilityValue

    // Then
    XCTAssertEqual(value?.toString, "Expanded")
  }

  @MainActor
  func testHeaderAccessibilityValue_WhenTheCardDoesNotOpen_ThenThereIsNone() {
    // Given
    let card = ExpandableCardView(
      header: ListItemData(mainContent: .text(.custom("PID"))),
      isExpandable: false
    ) {
      EmptyView()
    }

    // When
    let value = card.headerAccessibilityValue

    // Then
    XCTAssertNil(value)
  }
}
