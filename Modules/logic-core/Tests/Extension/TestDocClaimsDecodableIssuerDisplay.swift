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
import MdocDataModel18013
import logic_resources
@testable import logic_business
@testable import logic_core
@testable import logic_test

final class TestDocClaimsDecodableIssuerDisplay: EudiTest {

  private var deviceLanguage: String {
    Locale.current.systemLanguageCode ?? "en"
  }

  private func entry(language: String?, name: String?, logo: String?) -> DisplayMetadata {
    DisplayMetadata(
      name: name,
      localeIdentifier: language,
      logo: logo.map { LogoMetadata(urlString: $0) }
    )
  }

  private func document(issuerDisplay: [DisplayMetadata]?) -> any DocClaimsDecodable {
    StubDocument(
      id: "id",
      createdAt: Date(),
      issuerDisplay: issuerDisplay,
      docType: "eu.europa.ec.eudi.pid.1",
      docClaims: [],
      docDataFormat: .cbor,
      credentialPolicy: .rotateUse,
      ageOverXX: [:]
    )
  }

  // MARK: - The language the wallet shows

  func testIssuerNameAndLogo_WhenAnEntryCarriesTheDeviceLanguage_ThenBothComeFromThatEntry() {
    // Given
    let document = document(
      issuerDisplay: [
        entry(language: "zz", name: "Wrong language", logo: "https://issuer.example/zz.png"),
        entry(language: deviceLanguage, name: "Ministry of Interior", logo: "https://issuer.example/local.png")
      ]
    )

    // When
    let name = document.issuerName
    let logo = document.issuerLogo

    // Then
    XCTAssertEqual(name, "Ministry of Interior")
    XCTAssertEqual(logo, URL(string: "https://issuer.example/local.png"))
  }

  func testIssuerNameAndLogo_WhenNoEntryCarriesTheDeviceLanguage_ThenBothComeFromTheFirstEntry() {
    // Given
    let document = document(
      issuerDisplay: [
        entry(language: "zz", name: "First written", logo: "https://issuer.example/zz.png"),
        entry(language: "yy", name: "Second written", logo: "https://issuer.example/yy.png")
      ]
    )

    // When
    let name = document.issuerName
    let logo = document.issuerLogo

    // Then
    XCTAssertEqual(name, "First written")
    XCTAssertEqual(logo, URL(string: "https://issuer.example/zz.png"))
  }

  func testIssuerNameAndLogo_WhenTheEntryNamesARegionOrCase_ThenItStillMatches() {
    // Given
    let document = document(
      issuerDisplay: [
        entry(language: "zz", name: "Wrong language", logo: "https://issuer.example/zz.png"),
        entry(
          language: "\(deviceLanguage.uppercased())-GB",
          name: "Ministry of Interior",
          logo: "https://issuer.example/local.png"
        )
      ]
    )

    // When
    let name = document.issuerName
    let logo = document.issuerLogo

    // Then
    XCTAssertEqual(name, "Ministry of Interior")
    XCTAssertEqual(logo, URL(string: "https://issuer.example/local.png"))
  }

  // MARK: - Metadata the issuer left out

  func testIssuerNameAndLogo_WhenTheIssuerPublishedNoDisplay_ThenTheNameIsUnknownAndThereIsNoLogo() {
    // Given
    let document = document(issuerDisplay: nil)

    // When
    let name = document.issuerName
    let logo = document.issuerLogo

    // Then
    XCTAssertEqual(name, LocalizableStringKey.unknown.toString)
    XCTAssertNil(logo)
  }

  func testIssuerNameAndLogo_WhenTheDisplayIsEmpty_ThenTheNameIsUnknownAndThereIsNoLogo() {
    // Given
    let document = document(issuerDisplay: [])

    // When
    let name = document.issuerName
    let logo = document.issuerLogo

    // Then
    XCTAssertEqual(name, LocalizableStringKey.unknown.toString)
    XCTAssertNil(logo)
  }

  func testIssuerName_WhenTheMatchedEntryCarriesNoName_ThenTheNameIsUnknown() {
    // Given
    let document = document(
      issuerDisplay: [entry(language: deviceLanguage, name: nil, logo: "https://issuer.example/local.png")]
    )

    // When
    let name = document.issuerName
    let logo = document.issuerLogo

    // Then
    XCTAssertEqual(name, LocalizableStringKey.unknown.toString)
    XCTAssertEqual(logo, URL(string: "https://issuer.example/local.png"))
  }

  /// The entry for the wallet's language carries no logo while another entry does: the logo stays empty instead of
  /// being taken from the language the issuer happened to publish first.
  func testIssuerLogo_WhenTheMatchedEntryCarriesNoLogo_ThenThereIsNoLogo() {
    // Given
    let document = document(
      issuerDisplay: [
        entry(language: "zz", name: "Wrong language", logo: "https://issuer.example/zz.png"),
        entry(language: deviceLanguage, name: "Ministry of Interior", logo: nil)
      ]
    )

    // When
    let name = document.issuerName
    let logo = document.issuerLogo

    // Then
    XCTAssertEqual(name, "Ministry of Interior")
    XCTAssertNil(logo)
  }
}
