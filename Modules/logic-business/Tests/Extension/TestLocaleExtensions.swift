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

final class TestLocaleExtensions: EudiTest {

  func testParseDate_WhenTheDateIsInAServiceFormat_ThenReadsItInTheGregorianCalendar() {
    // Given
    let dates = [
      "1990-01-31",
      "31/01/1990",
      "1990-01-31T14:05:00",
      "1990-01-31T14:05:00.000"
    ]

    for date in dates {
      // When
      let parsed = Locale.current.parseDate(date: date)

      // Then
      XCTAssertEqual(
        parsed.map { Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: $0) },
        DateComponents(year: 1990, month: 1, day: 31),
        date
      )
    }
  }

  func testParseDate_WhenTheTextIsNoDate_ThenReturnsNil() {
    // Then
    XCTAssertNil(Locale.current.parseDate(date: "1234-5678-9012"))
  }

  func testLocalizedDateTime_WhenTheTextIsNoDate_ThenReturnsItUnchanged() {
    // Then
    XCTAssertEqual(Locale.current.localizedDateTime(date: "AB-123", uiFormatter: "dd MMM yyyy"), "AB-123")
  }

  func testLocalizedDateTime_WhenTheSameDateIsATextOrADate_ThenBothReadTheSame() throws {
    // Given
    let date = try XCTUnwrap(Locale.current.parseDate(date: "2027-12-05"))

    // When
    let fromText = Locale.current.localizedDateTime(date: "2027-12-05", uiFormatter: "dd MMM yyyy")
    let fromDate = Locale.current.localizedDateTime(date: date, uiFormatter: "dd MMM yyyy")

    // Then
    XCTAssertEqual(fromDate, fromText)
  }
}
