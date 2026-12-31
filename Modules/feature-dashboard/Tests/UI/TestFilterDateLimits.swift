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
@testable import feature_dashboard
@testable import logic_test

final class TestFilterDateLimits: EudiTest {

  func testInit_WhenTheChoiceIsInsideTheList_ThenTheLimitsAreThoseOfTheList() {
    // When
    let limits = makeLimits(chosen: 3...7, list: 1...9)

    // Then
    XCTAssertEqual(limits.startDate, day(1)...day(7))
    XCTAssertEqual(limits.endDate, day(3)...day(9))
  }

  /// 1. The user filters the history by its first days and deletes the entries it then shows.
  /// 2. The user opens the filters again.
  ///
  /// Expected result: the choice can still be shown and changed.
  func testInit_WhenTheEntriesOfTheChoiceWereDeleted_ThenTheChoiceStaysInsideTheLimits() {
    // When
    let limits = makeLimits(chosen: 1...5, list: 6...9)

    // Then
    XCTAssertEqual(limits.startDate, day(1)...day(5))
    XCTAssertEqual(limits.endDate, day(1)...day(9))
  }

  func testInit_WhenTheLastEntriesOfTheListWereDeleted_ThenTheChoiceStaysInsideTheLimits() {
    // When
    let limits = makeLimits(chosen: 6...9, list: 1...5)

    // Then
    XCTAssertEqual(limits.startDate, day(1)...day(9))
    XCTAssertEqual(limits.endDate, day(6)...day(9))
  }

  func testInit_WhenTheStartIsLaterThanTheEnd_ThenTheRangesStillStartBeforeTheirEnd() {
    // When
    let limits = makeLimits(start: 6, end: 5, list: 6...6)
    let laterLimits = makeLimits(start: 6, end: 5, list: 5...5)

    // Then
    XCTAssertEqual(limits.startDate, day(5)...day(5))
    XCTAssertEqual(laterLimits.endDate, day(6)...day(6))
  }
}

private extension TestFilterDateLimits {

  func makeLimits(chosen: ClosedRange<Int>, list: ClosedRange<Int>) -> FilterDateLimits {
    makeLimits(start: chosen.lowerBound, end: chosen.upperBound, list: list)
  }

  func makeLimits(start: Int, end: Int, list: ClosedRange<Int>) -> FilterDateLimits {
    FilterDateLimits(
      chosenStartDate: day(start),
      chosenEndDate: day(end),
      minStartDate: day(list.lowerBound),
      maxEndDate: day(list.upperBound)
    )
  }

  func day(_ number: Int) -> Date {
    Date(timeIntervalSince1970: TimeInterval(number * 24 * 60 * 60))
  }
}
