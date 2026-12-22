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
@testable import feature_common
@testable import logic_test

final class TestUIConfigLog: EudiTest {

  private let personal = "personal"

  func testLog_WhenTheConfigCarriesAnOfferOrANameOrADocument_ThenHoldsNoneOfIt() {
    // Given
    let details = AppRoute.featureDashboardModule(.documentDetails(id: personal))
    let configs: [any UIConfigType] = [
      IssuanceCodeUiConfig(
        offerUri: "openid-credential-offer://?credential_offer=\(personal)",
        issuerName: personal,
        txCodeLength: 4,
        docOffers: [],
        successNavigation: .push(details),
        navigationCancelType: .popTo(details)
      ),
      IssuanceFlowUiConfig(flow: .extraDocument(filterType: .other(formatType: personal))),
      DocumentSuccessUIConfig(
        successNavigation: .push(screen: details),
        relyingParty: personal,
        relyingPartyIsTrusted: true,
        isIssuingDocument: false,
        notIssuedDocumentNames: [personal]
      ),
      UIConfig.Success(
        title: .init(value: .custom(personal)),
        subtitle: .custom(personal),
        buttons: [],
        visualKind: .defaultIcon
      ),
      ScannerUiConfig(flow: .issuing(successNavigation: .push(details), cancelNavigation: .popTo(details)))
    ]

    // Then
    for config in configs {
      XCTAssertFalse(config.log.contains(personal), "\(type(of: config))")
    }
  }
}
