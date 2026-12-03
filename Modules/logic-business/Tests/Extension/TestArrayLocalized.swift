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
@testable import logic_business
@testable import logic_test

final class TestArrayLocalized: EudiTest {

  // MARK: - Fixture

  /// One entry of issuer metadata: a language tag, the name published for it and the logo published beside it.
  private struct Entry {
    let language: String?
    let name: String
    var logo: String = ""
  }

  private let english = Entry(language: "en", name: "PID (MSO Mdoc)")
  private let slovak = Entry(language: "sk", name: "Osobný identifikačný doklad (MSO Mdoc)")

  private func name(of entries: [Entry]?, uiCulture: String?) -> String? {
    entries.localizedElement(uiCulture: uiCulture) { $0.language }?.name
  }

  // MARK: - The language the wallet shows

  func testLocalizedElement_WhenAnEntryCarriesTheLanguage_ThenReturnsThatEntry() {
    // Given
    let entries = [english, slovak]

    // When
    let localized = name(of: entries, uiCulture: "sk")

    // Then
    XCTAssertEqual(localized, slovak.name)
  }

  func testLocalizedElement_WhenNoEntryCarriesTheLanguage_ThenReturnsTheFirstEntry() {
    // Given
    let entries = [english, slovak]

    // When
    let localized = name(of: entries, uiCulture: "el")

    // Then
    XCTAssertEqual(localized, english.name)
  }

  func testLocalizedElement_WhenThereIsOnlyOneLanguage_ThenReturnsIt() {
    // Given
    let entries = [english]

    // When
    let localized = name(of: entries, uiCulture: "sk")

    // Then
    XCTAssertEqual(localized, english.name)
  }

  // MARK: - Region, script and case

  func testLocalizedElement_WhenTheEntryNamesARegion_ThenItsLanguageStillMatches() {
    // Given
    let entries = [Entry(language: "en-US", name: "regional")]

    // When
    let localized = name(of: entries, uiCulture: "en")

    // Then
    XCTAssertEqual(localized, "regional")
  }

  func testLocalizedElement_WhenTheWalletLanguageNamesARegion_ThenABareEntryStillMatches() {
    // Given
    let entries = [Entry(language: "sk", name: "bare"), english]

    // When
    let localized = name(of: entries, uiCulture: "sk-SK")

    // Then
    XCTAssertEqual(localized, "bare")
  }

  func testLocalizedElement_WhenTheTagsUseOtherSeparatorsOrCases_ThenTheyStillMatch() {
    // Given
    let underscored = [Entry(language: "en_US", name: "underscored")]
    let shouted = [Entry(language: "EN-us", name: "shouted")]

    // When
    let underscoredName = name(of: underscored, uiCulture: "en")
    let shoutedName = name(of: shouted, uiCulture: "en")

    // Then
    XCTAssertEqual(underscoredName, "underscored")
    XCTAssertEqual(shoutedName, "shouted")
  }

  func testLocalizedElement_WhenTheEntryNamesAScript_ThenItsLanguageStillMatches() {
    // Given
    let entries = [Entry(language: "zh-Hant-TW", name: "traditional")]

    // When
    let localized = name(of: entries, uiCulture: "zh")

    // Then
    XCTAssertEqual(localized, "traditional")
  }

  // MARK: - No preference and no entries

  func testLocalizedElement_WhenNoLanguageIsAsked_ThenReturnsTheFirstEntry() {
    // Given
    let entries = [english, slovak]

    // When
    let localized = name(of: entries, uiCulture: nil)

    // Then
    XCTAssertEqual(localized, english.name)
  }

  func testLocalizedElement_WhenTheAskedLanguageIsEmpty_ThenReturnsTheFirstEntry() {
    // Given
    let entries = [english, slovak]

    // When
    let localized = name(of: entries, uiCulture: "")

    // Then
    XCTAssertEqual(localized, english.name)
  }

  func testLocalizedElement_WhenThereAreNoEntries_ThenReturnsNil() {
    // Given
    let entries: [Entry] = []

    // When
    let localized = name(of: entries, uiCulture: "sk")

    // Then
    XCTAssertNil(localized)
  }

  func testLocalizedElement_WhenTheIssuerPublishedNoMetadata_ThenReturnsNil() {
    // Given
    let entries: [Entry]? = nil

    // When
    let localized = name(of: entries, uiCulture: "sk")

    // Then
    XCTAssertNil(localized)
  }

  // MARK: - Entries the issuer left incomplete

  func testLocalizedElement_WhenAnEntryCarriesNoLanguage_ThenItIsPassedOver() {
    // Given
    let entries = [Entry(language: nil, name: "untagged"), slovak]

    // When
    let localized = name(of: entries, uiCulture: "sk")

    // Then
    XCTAssertEqual(localized, slovak.name)
  }

  func testLocalizedElement_WhenNoEntryCarriesALanguage_ThenReturnsTheFirstEntry() {
    // Given
    let entries = [Entry(language: nil, name: "untagged"), Entry(language: nil, name: "other")]

    // When
    let localized = name(of: entries, uiCulture: "sk")

    // Then
    XCTAssertEqual(localized, "untagged")
  }

  func testLocalizedElement_WhenTwoEntriesCarryTheLanguage_ThenReturnsTheFirstOfThem() {
    // Given
    let entries = [english, Entry(language: "sk", name: "first"), Entry(language: "sk-SK", name: "second")]

    // When
    let localized = name(of: entries, uiCulture: "sk")

    // Then
    XCTAssertEqual(localized, "first")
  }

  // MARK: - One lookup serves every value of an entry

  func testLocalizedElement_WhenSeveralValuesAreRead_ThenTheyComeFromTheSameEntry() {
    // Given
    let entries = [
      Entry(language: "en", name: "EN name", logo: "en.png"),
      Entry(language: "sk", name: "SK name", logo: "sk.png")
    ]

    // When
    let localized = entries.localizedElement(uiCulture: "sk") { $0.language }

    // Then
    XCTAssertEqual(localized?.name, "SK name")
    XCTAssertEqual(localized?.logo, "sk.png")
  }

  // MARK: - The language of a tag

  func testLanguageCode_WhenTheTagCarriesARegionScriptOrCase_ThenReturnsItsLanguage() {
    // Given, When, Then
    XCTAssertEqual("en".languageCode, "en")
    XCTAssertEqual("en-US".languageCode, "en")
    XCTAssertEqual("en_US".languageCode, "en")
    XCTAssertEqual("EN-us".languageCode, "en")
    XCTAssertEqual("zh-Hant-TW".languageCode, "zh")
  }

  func testLanguageCode_WhenTheLanguageIsNotTwoLetters_ThenItIsKept() {
    // Given, When, Then
    XCTAssertEqual("fil".languageCode, "fil")
  }

  func testLanguageCode_WhenTheTagNamesNoLanguage_ThenReturnsNil() {
    // Given, When, Then
    XCTAssertNil("".languageCode)
  }
}
