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

final class TestStringLanguageCode: EudiTest {

  func testLanguageCode_WhenTheTagCarriesARegionScriptOrCase_ThenReturnsItsLanguage() {
    // Given
    let tags = ["en", "en-US", "en_US", "EN-us", "zh-Hant-TW"]

    // When
    let languages = tags.map(\.languageCode)

    // Then
    XCTAssertEqual(languages, ["en", "en", "en", "en", "zh"])
  }

  func testLanguageCode_WhenTheLanguageIsNotTwoLetters_ThenItIsKept() {
    // When
    let language = "fil".languageCode

    // Then
    XCTAssertEqual(language, "fil")
  }

  func testLanguageCode_WhenTheTagNamesNoLanguage_ThenReturnsNil() {
    // When
    let language = "".languageCode

    // Then
    XCTAssertNil(language)
  }
}
