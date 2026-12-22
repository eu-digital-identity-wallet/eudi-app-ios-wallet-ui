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

final class TestAppRoute: EudiTest {

  private let personal = "personal"

  func testInfo_WhenARouteCarriesADocumentATransactionOrAName_ThenTheArgumentsHoldNoneOfIt() {
    // Given
    let remote = MockRemoteSessionCoordinator(session: PresentationSession.fixture)
    let proximity = MockProximitySessionCoordinator(session: PresentationSession.fixture)
    let details = AppRoute.featureDashboardModule(.documentDetails(id: personal))
    let routes: [AppRoute] = [
      details,
      .featureDashboardModule(.transactionDetails(id: personal)),
      .featureDashboardModule(.transactionAction(id: personal, action: .requestDataDeletion)),
      .featureDashboardModule(.transactionActionHistory(id: personal, action: .requestDataDeletion)),
      .featurePresentationModule(
        .presentationLoader(
          relyingParty: personal,
          relyingPartyisTrusted: true,
          presentationCoordinator: remote,
          originator: details,
          items: []
        )
      ),
      .featureProximityModule(
        .proximityLoader(
          relyingParty: personal,
          relyingPartyisTrusted: true,
          presentationCoordinator: proximity,
          originator: details,
          items: []
        )
      )
    ]

    // Then
    for route in routes {
      XCTAssertFalse(route.info.arguments.description.contains(personal), route.info.key)
    }
  }
}
