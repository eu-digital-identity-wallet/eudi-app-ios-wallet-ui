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
@testable import logic_ui
@testable import logic_core
@testable import logic_test

final class TestUIConfig: EudiTest {

  private let personal = "personal"

  func testLog_WhenTheConfigCarriesALink_ThenNamesOnlyItsArgumentsAndTheNextScreens() {
    // Given
    let config = UIConfig.Generic(
      arguments: ["uri": "openid-credential-offer://?credential_offer=\(personal)"],
      navigationSuccessType: .push(.featureDashboardModule(.documentDetails(id: personal))),
      navigationCancelType: .popTo(.featureDashboardModule(.dashboard))
    )

    // When
    let log = config.log

    // Then
    XCTAssertEqual(log, "arguments: uri onSuccessNav: push to DocumentDetails onCancelNav: pop to Dashboard")
  }

  func testNavigationTypes_WhenTheyCarryARouteOrALink_ThenNameOnlyTheScreen() throws {
    // Given
    let details = AppRoute.featureDashboardModule(.documentDetails(id: personal))
    let link = try XCTUnwrap(URL(string: "https://verifier.example/\(personal)"))

    // Then
    XCTAssertEqual(UIConfig.TwoWayNavigationType.popTo(details).key, "pop to DocumentDetails")
    XCTAssertEqual(UIConfig.ThreeWayNavigationType.push(details).key, "push to DocumentDetails")
    XCTAssertEqual(UIConfig.DeepLinkNavigationType.pop(screen: details).type, "pop to DocumentDetails")
    XCTAssertEqual(UIConfig.DeepLinkNavigationType.push(screen: details).type, "push to DocumentDetails")
    XCTAssertEqual(UIConfig.DeepLinkNavigationType.deepLink(link: link, popToScreen: details).type, "open link")
  }
}
