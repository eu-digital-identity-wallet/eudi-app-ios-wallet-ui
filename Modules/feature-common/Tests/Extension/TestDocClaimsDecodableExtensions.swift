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
import MdocDataModel18013
@testable import feature_common
@testable import feature_test
@testable import logic_test
@testable import logic_ui

final class TestDocClaimsDecodableExtensions: EudiTest {

  func testParseClaim_WhenTheClaimIsAYesNoValue_ThenShowsYesOrNoInEveryFormat() {
    // Given
    let values: [(claim: DocClaim, text: String)] = [
      (DocClaim(name: "age_over_18", dataValue: .boolean(true), stringValue: "true"), "yes"),
      (DocClaim(name: "18", dataValue: .boolean(true), stringValue: "Y"), "yes"),
      (DocClaim(name: "age_over_65", dataValue: .boolean(false), stringValue: "false"), "no"),
      (DocClaim(name: "65", dataValue: .boolean(false), stringValue: "N"), "no")
    ]

    for (claim, text) in values {
      // When
      let items = Constants.createEuPidModel().parseClaim(documentId: "pid", isSensitive: false, input: [claim])

      // Then
      guard case .single(let item) = items.first else {
        return XCTFail("Expected one row for \(claim.name)")
      }
      XCTAssertEqual(item.collapsed.mainContent, .text(.custom(text)), claim.name)
      XCTAssertEqual(item.collapsed.overlineText, .custom(claim.name))
    }
  }
}
