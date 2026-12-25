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
import logic_resources
@testable import logic_ui
@testable import logic_test

final class TestToolBarContent: EudiTest {

  @MainActor
  func testAccessibilityValue_WhenTheActionHasTheIndicator_ThenReadsActive() {
    // Given
    let action = filtersAction(hasIndicator: true)

    // When
    let value = action.accessibilityValue

    // Then
    XCTAssertEqual(value?.toString, "Active")
  }

  @MainActor
  func testAccessibilityValue_WhenTheActionHasNoIndicator_ThenThereIsNone() {
    // Then
    XCTAssertNil(filtersAction(hasIndicator: false).accessibilityValue)
    XCTAssertNil(filtersAction(hasIndicator: nil).accessibilityValue)
  }
}

private extension TestToolBarContent {

  @MainActor
  func filtersAction(hasIndicator: Bool?) -> ToolBarContent.Action {
    ToolBarContent.Action(
      image: Theme.shared.image.filterMenuIcon,
      accessibilityLocator: ToolbarLocators.filterButton,
      accessibilityLabel: .filtersIconDescription,
      hasIndicator: hasIndicator
    )
  }
}
