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
import OpenID4VCI
@testable import logic_business
@testable import logic_core
@testable import logic_test

final class TestDisplayExtensions: EudiTest {

  private let configurationId = "eu.europa.ec.eudi.pid_mdoc"

  func testGetName_WhenAnEntryCarriesTheLanguage_ThenReturnsItsName() {
    // Given
    let displays = [
      Display(name: "PID (MSO Mdoc)", locale: "en"),
      Display(name: "Osobný identifikačný doklad (MSO Mdoc)", locale: "sk")
    ]

    // When
    let name = displays.getName(uiCulture: "sk", fallback: configurationId)

    // Then
    XCTAssertEqual(name, "Osobný identifikačný doklad (MSO Mdoc)")
  }

  func testGetName_WhenTheLanguageIsTheFirstEntrys_ThenReturnsIt() {
    // Given
    let displays = [
      Display(name: "PID (MSO Mdoc)", locale: "en"),
      Display(name: "Osobný identifikačný doklad (MSO Mdoc)", locale: "sk")
    ]

    // When
    let name = displays.getName(uiCulture: "en", fallback: configurationId)

    // Then
    XCTAssertEqual(name, "PID (MSO Mdoc)")
  }

  func testGetName_WhenNoEntryCarriesTheLanguage_ThenReturnsTheFirstName() {
    // Given
    let displays = [
      Display(name: "PID (MSO Mdoc)", locale: "en"),
      Display(name: "Osobný identifikačný doklad (MSO Mdoc)", locale: "sk")
    ]

    // When
    let name = displays.getName(uiCulture: "el", fallback: configurationId)

    // Then
    XCTAssertEqual(name, "PID (MSO Mdoc)")
  }

  func testGetName_WhenTheEntryNamesARegion_ThenItsLanguageStillMatches() {
    // Given
    let displays = [
      Display(name: "Wrong language", locale: "zz"),
      Display(name: "Driving Licence", locale: "en-US")
    ]

    // When
    let name = displays.getName(uiCulture: "en", fallback: configurationId)

    // Then
    XCTAssertEqual(name, "Driving Licence")
  }

  func testGetName_WhenTheIssuerPublishesOneLanguage_ThenItIsUsedWhateverTheWalletShows() {
    // Given
    let displays = [Display(name: "PID (MSO Mdoc)", locale: "en")]

    // When
    let name = displays.getName(uiCulture: "sk", fallback: configurationId)

    // Then
    XCTAssertEqual(name, "PID (MSO Mdoc)")
  }

  func testGetName_WhenNoLanguageIsAsked_ThenReturnsTheFirstName() {
    // Given
    let displays = [
      Display(name: "PID (MSO Mdoc)", locale: "en"),
      Display(name: "Osobný identifikačný doklad (MSO Mdoc)", locale: "sk")
    ]

    // When
    let name = displays.getName(uiCulture: nil, fallback: configurationId)

    // Then
    XCTAssertEqual(name, "PID (MSO Mdoc)")
  }

  func testGetName_WhenTheIssuerPublishedNoDisplay_ThenReturnsTheFallback() {
    // Given
    let displays: [Display] = []

    // When
    let name = displays.getName(uiCulture: "sk", fallback: configurationId)

    // Then
    XCTAssertEqual(name, configurationId)
  }

  func testGetName_WhenTheEntryCarriesNoName_ThenReturnsTheFallback() {
    // Given
    let displays = [Display(name: nil, locale: "sk")]

    // When
    let name = displays.getName(uiCulture: "sk", fallback: configurationId)

    // Then
    XCTAssertEqual(name, configurationId)
  }
}
