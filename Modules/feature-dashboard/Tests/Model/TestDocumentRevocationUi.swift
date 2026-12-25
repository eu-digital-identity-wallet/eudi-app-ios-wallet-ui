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
@testable import logic_core
@testable import logic_resources
@testable import logic_test
@testable import feature_test
@testable import feature_dashboard

final class TestDocumentRevocationUi: EudiTest {

  func testTransformToDocumentTabUi_WhenSuspended_ThenShowsSuspended() {
    // When
    let model = Constants.createEuPidModel().transformToDocumentTabUi(
      categories: [:],
      revocationStatus: .suspended,
      issuerLogoOrigins: IssuerLogoOrigins(logoOriginsByIssuer: [:])
    )

    // Then
    XCTAssertEqual(model.value.state, .suspended)
    XCTAssertEqual(model.listItem.supportingText, .suspended)
  }

  func testTransformToDocumentTabUi_WhenRevoked_ThenShowsRevoked() {
    // When
    let model = Constants.createEuPidModel().transformToDocumentTabUi(
      categories: [:],
      revocationStatus: .revoked,
      issuerLogoOrigins: IssuerLogoOrigins(logoOriginsByIssuer: [:])
    )

    // Then
    XCTAssertEqual(model.value.state, .revoked)
    XCTAssertEqual(model.listItem.supportingText, .revoked)
  }

  func testTransformToDocumentTabUi_WhenUnrecognised_ThenShowsRevoked() {
    // When
    let model = Constants.createEuPidModel().transformToDocumentTabUi(
      categories: [:],
      revocationStatus: .unrecognised,
      issuerLogoOrigins: IssuerLogoOrigins(logoOriginsByIssuer: [:])
    )

    // Then
    XCTAssertEqual(model.value.state, .revoked)
    XCTAssertEqual(model.listItem.supportingText, .revoked)
  }

  func testTransformToDocumentTabUi_WhenNoRecord_ThenShowsIssued() {
    // When
    let model = Constants.createEuPidModel().transformToDocumentTabUi(
      categories: [:],
      revocationStatus: nil,
      issuerLogoOrigins: IssuerLogoOrigins(logoOriginsByIssuer: [:])
    )

    // Then
    XCTAssertEqual(model.value.state, .issued)
  }

  func testTransformToIssuerDetailsCardDataUi_WhenSuspended_ThenShowsSuspendedTexts() {
    // When
    let card = Constants.createEuPidModel().transformToIssuerDetailsCardDataUi(revocationStatus: .suspended, issuerLogoOrigins: Self.noOrigins)

    // Then
    XCTAssertEqual(card.documentState, .suspended)
    XCTAssertEqual(card.dateText, .documentDetailsSuspendedDocument)
    XCTAssertEqual(card.expandedMessageText, .documentDetailsIssuerCardSuspendedMessageText)
    XCTAssertNil(card.expandedActionButtonText)
  }

  func testTransformToIssuerDetailsCardDataUi_WhenNoRecord_ThenIsNotRevokedOrSuspended() {
    // When
    let card = Constants.createEuPidModel().transformToIssuerDetailsCardDataUi(revocationStatus: nil, issuerLogoOrigins: Self.noOrigins)

    // Then
    XCTAssertNotEqual(card.documentState, .revoked)
    XCTAssertNotEqual(card.documentState, .suspended)
  }

  func testTransformToIssuerDetailsCardDataUi_WhenRevoked_ThenShowsRevokedTexts() {
    // When
    let card = Constants.createEuPidModel().transformToIssuerDetailsCardDataUi(revocationStatus: .revoked, issuerLogoOrigins: Self.noOrigins)

    // Then
    XCTAssertEqual(card.documentState, .revoked)
    XCTAssertEqual(card.dateText, .documentDetailsRevokedDocument)
    XCTAssertEqual(card.expandedMessageText, .documentDetailsIssuerCardRevokedMessageText)
  }

  func testTransformToIssuerDetailsCardDataUi_WhenUnrecognised_ThenShowsRevokedTexts() {
    // When
    let card = Constants.createEuPidModel().transformToIssuerDetailsCardDataUi(revocationStatus: .unrecognised, issuerLogoOrigins: Self.noOrigins)

    // Then
    XCTAssertEqual(card.documentState, .revoked)
    XCTAssertEqual(card.dateText, .documentDetailsRevokedDocument)
    XCTAssertEqual(card.expandedMessageText, .documentDetailsIssuerCardRevokedMessageText)
  }

  func testTransformToIssuerDetailsCardDataUi_WhenTheStatusCouldNotBeRefreshed_ThenFlagsTheCard() {
    // When
    let failed = Constants.createEuPidModel().transformToIssuerDetailsCardDataUi(
      revocationStatus: nil,
      hasStatusRefreshFailed: true,
      issuerLogoOrigins: Self.noOrigins
    )
    let refreshed = Constants.createEuPidModel().transformToIssuerDetailsCardDataUi(revocationStatus: nil, issuerLogoOrigins: Self.noOrigins)

    // Then
    XCTAssertTrue(failed.hasStatusRefreshFailed)
    XCTAssertFalse(refreshed.hasStatusRefreshFailed)
  }

  func testTransformToDocumentTabUi_WhenTheLogoIsOffTheIssuersOrigins_ThenTheListRowShowsThePlaceholder() {
    // When
    let model = Constants.createEuPidModel(
      issuerLogo: "https://tracker.example/p.png",
      credentialIssuerIdentifier: "https://issuer.example"
    ).transformToDocumentTabUi(categories: [:], revocationStatus: nil, issuerLogoOrigins: Self.noOrigins)

    // Then
    XCTAssertNil(model.value.image?.url)
    XCTAssertNil(Self.listRowLogo(model))
  }

  func testTransformToDocumentTabUi_WhenTheLogoIsOnTheIssuersOrigin_ThenTheListRowShowsIt() {
    // Given
    let logo = URL(string: "https://issuer.example/logo.png")!

    // When
    let model = Constants.createEuPidModel(
      issuerLogo: logo.absoluteString,
      credentialIssuerIdentifier: "https://issuer.example"
    ).transformToDocumentTabUi(categories: [:], revocationStatus: nil, issuerLogoOrigins: Self.noOrigins)

    // Then
    XCTAssertEqual(Self.listRowLogo(model), logo)
  }

  func testTransformToIssuerDetailsCardDataUi_WhenTheLogoIsOffTheIssuersOrigins_ThenTheCardHasNoLogo() {
    // Given
    let issuer = "https://issuer.example"
    let offOrigin = Constants.createEuPidModel(issuerLogo: "https://tracker.example/p.png", credentialIssuerIdentifier: issuer)
    let onOrigin = Constants.createEuPidModel(issuerLogo: "https://issuer.example/logo.png", credentialIssuerIdentifier: issuer)

    // When
    let offOriginCard = offOrigin.transformToIssuerDetailsCardDataUi(revocationStatus: nil, issuerLogoOrigins: Self.noOrigins)
    let onOriginCard = onOrigin.transformToIssuerDetailsCardDataUi(revocationStatus: nil, issuerLogoOrigins: Self.noOrigins)

    // Then
    XCTAssertNil(offOriginCard.issuerLogo)
    XCTAssertEqual(
      onOriginCard.issuerLogo,
      URL(string: "https://issuer.example/logo.png")
    )
  }

  func testTransformToDocumentTabUi_WhenABlockedDocumentHasExpired_ThenTheBlockIsShown() {
    // Given
    let expired = Constants.createEuPidModel(validUntil: Date.now.addingTimeInterval(-1))
    let blocks: [(DocumentRevocationStatus?, LocalizableStringKey)] = [
      (.revoked, .revoked), (.suspended, .suspended), (nil, .expired)
    ]

    for (status, expected) in blocks {
      // When
      let model = expired.transformToDocumentTabUi(
        categories: [:],
        revocationStatus: status,
        documentIsLowOnCredentials: true,
        issuerLogoOrigins: Self.noOrigins
      )

      // Then
      XCTAssertEqual(model.listItem.supportingText, expected)
      XCTAssertEqual(Self.trailingColor(model), Theme.shared.color.red)
    }
  }

  func testTransformToDocumentTabUi_WhenFewInstancesRemain_ThenTheIndicatorSaysSo() {
    // When
    let few = Constants.createEuPidModel().transformToDocumentTabUi(
      categories: [:],
      revocationStatus: nil,
      documentIsLowOnCredentials: true,
      issuerLogoOrigins: Self.noOrigins
    )
    let enough = Constants.createEuPidModel()
      .transformToDocumentTabUi(categories: [:], revocationStatus: nil, issuerLogoOrigins: Self.noOrigins)

    // Then
    XCTAssertEqual(few.listItem.trailingAccessibilityLabel, .lowOnCredentialsIconDescription)
    XCTAssertNil(enough.listItem.trailingAccessibilityLabel)
  }

  func testTransformToDocumentTabUi_WhenTheRowSaysWhyTheDocumentIsBlocked_ThenTheIndicatorIsNotRead() {
    // Given
    let expired = Constants.createEuPidModel(validUntil: Date.now.addingTimeInterval(-1))
    let documents: [(any DocClaimsDecodable, DocumentRevocationStatus?)] = [
      (Constants.createEuPidModel(), .revoked), (Constants.createEuPidModel(), .suspended), (expired, nil)
    ]

    for (document, status) in documents {
      // When
      let model = document.transformToDocumentTabUi(
        categories: [:],
        revocationStatus: status,
        documentIsLowOnCredentials: true,
        issuerLogoOrigins: Self.noOrigins
      )

      // Then
      XCTAssertNil(model.listItem.trailingAccessibilityLabel)
    }
  }

  func testTransformToDocumentTabUi_WhenTheValidityEndsLaterToday_ThenItHasNotExpired() {
    // When
    let ended = Constants.createEuPidModel(validUntil: Date.now.addingTimeInterval(-1))
      .transformToDocumentTabUi(categories: [:], revocationStatus: nil, issuerLogoOrigins: Self.noOrigins)
    let ending = Constants.createEuPidModel(validUntil: Date.now.addingTimeInterval(60))
      .transformToDocumentTabUi(categories: [:], revocationStatus: nil, issuerLogoOrigins: Self.noOrigins)

    // Then
    XCTAssertTrue(ended.value.hasExpired)
    XCTAssertFalse(ending.value.hasExpired)
  }

  func testTransformToIssuerDetailsCardDataUi_WhenTheDocumentHasNoEndOfValidity_ThenTheCardShowsNoDate() {
    // When
    let card = Constants.createEuPidModel()
      .transformToIssuerDetailsCardDataUi(revocationStatus: nil, issuerLogoOrigins: Self.noOrigins)

    // Then
    XCTAssertNil(card.dateText)
  }
}

private extension TestDocumentRevocationUi {

  static let noOrigins = IssuerLogoOrigins(logoOriginsByIssuer: [:])

  static func listRowLogo(_ model: DocumentTabUIModel) -> URL? {
    guard case .remoteImage(let url, _) = model.listItem.leadingContent else { return nil }
    return url
  }

  static func trailingColor(_ model: DocumentTabUIModel) -> Color? {
    guard case .textWithIcon(_, let color, _) = model.listItem.trailingContent else { return nil }
    return color
  }
}
