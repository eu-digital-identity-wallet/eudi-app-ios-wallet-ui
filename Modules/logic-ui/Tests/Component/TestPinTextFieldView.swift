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

/// Checks what the field for a PIN or a code gives VoiceOver. The rendered accessibility tree cannot be read in this
/// project's unit tests; how VoiceOver speaks it is checked in the simulator.
final class TestPinTextFieldView: EudiTest {

  @MainActor
  func testAccessibilityText_WhenTheEntryIsSecure_ThenNoDigitIsReadAloud() {
    // Given
    let field = field(isSecureEntry: true)

    // Then
    XCTAssertEqual(field.accessibilityText(for: "135"), "•••")
    XCTAssertEqual(field.accessibilityText(for: ""), "")
  }

  @MainActor
  func testAccessibilityText_WhenTheEntryIsNotSecure_ThenTheTypedTextIsRead() {
    // Given
    let field = field(isSecureEntry: false)

    // Then
    XCTAssertEqual(field.accessibilityText(for: "135"), "135")
  }

  @MainActor
  func testAccessibilityName_WhenABoxIsRead_ThenItSaysItsPlaceAndTheFirstAlsoWhatToType() {
    // Given
    let field = field(isSecureEntry: true)

    // Then
    XCTAssertEqual(
      field.accessibilityName(ofDigitAt: 0),
      "\(LocalizableStringKey.enterYourPin.toString), \(LocalizableStringKey.pinDigitDescription(["1", "6"]).toString)"
    )
    XCTAssertEqual(
      field.accessibilityName(ofDigitAt: 5),
      LocalizableStringKey.pinDigitDescription(["6", "6"]).toString
    )
  }
}

private extension TestPinTextFieldView {

  @MainActor
  func field(isSecureEntry: Bool) -> PinTextFieldView {
    PinTextFieldView(
      accessibilityName: .enterYourPin,
      numericText: .constant(""),
      maxDigits: 6,
      isSecureEntry: isSecureEntry
    )
  }
}
