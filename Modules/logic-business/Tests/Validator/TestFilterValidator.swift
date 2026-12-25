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
import Combine
@testable import logic_business
@testable import logic_test

final class TestFilterValidator: EudiTest {
  var filterValidator: FilterValidator!

  override func setUp() {
    super.setUp()
    self.filterValidator = FilterValidatorImpl()
  }

  override func tearDown() {
    filterValidator = nil
    super.tearDown()
  }

  func testInitializeValidator_WhenInitialised_ThenKeepsTheAppliedFilters() async {
    // Given
    let expectedFilters = filtersWithSingleSelection
    let expectedFilterableList = filterableList

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    // Then
    guard let filterValidatorImpl = filterValidator as? FilterValidatorImpl else {
      XCTFail("FilterValidator should be of type FilterValidatorImpl")
      return
    }
    let appliedFilters = await filterValidatorImpl.appliedFiltersForTesting
    XCTAssertEqual(
      appliedFilters.filterGroups.count,
      expectedFilters.filterGroups.count
    )
  }

  func testInitializeValidator_WhenApplyFilters_ThenEmitsFilterApplyResult() async {
    // Given
    let expectedFilters = filtersWithSingleSelection
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.applyFilters(sortOrder: .ascending)

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterApplyResult(_, let updatedFilters, _):
        XCTAssertEqual(updatedFilters.filterGroups.count, expectedFilters.filterGroups.count)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    default:
      XCTFail("Expected success, got \(partial)")
    }
  }

  func testInitializeValidator_WhenTheListIsLoadedAgain_ThenASingleSelectionStays() async {
    // When
    let selection = await selectionAfterRefresh(of: filtersWithSingleSelection, picking: "2")

    // Then
    XCTAssertEqual(selection, ["2"])
  }

  /// 1. The user unticks a filter in the sheet.
  /// 2. The list is read again, and a filter is new.
  /// 3. The user applies the choice.
  ///
  /// Expected result: the new filter is ticked, so its items aren't hidden, and the choice of the user stays.
  func testInitializeValidator_WhenAFilterAppearsWhileTheUserChooses_ThenItIsAppliedWithTheChoice() async {
    // Given
    let filters = filtersWithMultipleSelectionSize3
    let groupId = filters.filterGroups[0].id
    let known = filters.filterGroups[0].filters
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()
    await filterValidator.initializeValidator(filters: filters, filterableList: filterableList)
    await filterValidator.updateFilter(filterGroupId: groupId, filterId: known[0].id)

    // When
    await filterValidator.initializeValidator(
      filters: filtersWithMultipleSelectionSize4,
      filterableList: filterableList
    )
    await filterValidator.applyFilters(sortOrder: .ascending)

    // Then
    let applied = await newestAppliedFilters(in: &stream)
    XCTAssertEqual(applied?.count, known.count + 1)
    XCTAssertEqual(applied?.first?.selected, !known[0].selected)
    XCTAssertEqual(applied?.last?.selected, true)
  }

  func testInitializeValidator_WhenCalledTwiceWithDifferentFilters_ThenEmitsMergedFilterUpdate() async {
    // Given
    let initialFilters = filtersWithMultipleSelectionSize3
    let updatedFilters = filtersWithMultipleSelectionSize4
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: initialFilters,
      filterableList: expectedFilterableList
    )
    await filterValidator.initializeValidator(
      filters: updatedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.applyFilters(sortOrder: .ascending)

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterApplyResult(_, let updatedFilters, _):
        XCTAssertEqual(
          updatedFilters.filterGroups.first?.filters.first?.selected,
          initialFilters.filterGroups.first?.filters.first?.selected
        )
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  func testUpdateFilters_WhenCalledAppliedFilters_ThenEmitsCorrectFilterUpdate() async {
    // Given
    let expectedFilters = filtersWithSingleSelection
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.updateFilter(
      filterGroupId: singleSelectionGroup.id,
      filterId: filterItemsSingle[2].id
    )

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterUpdateResult(let updatedFilters):
          let updated = updatedFilters.filterGroups.first
          XCTAssertTrue(updated?.filters.first {
            $0.id == filterItemsSingle[2].id
          }?.selected ?? false)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  func testUpdateDateFilters_WhenCalledAppliedFilters_ThenEmitsCorrectFilterUpdate() async {
    // Given
    let expectedFilters = filtersWithSingleSelection
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.updateDateFilters(
      filterGroupId: singleSelectionGroup.id,
      filterId: filterItemsSingle[2].id,
      startDate: Date(),
      endDate: Date()
    )

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterUpdateResult(let updatedFilters):
          let updated = updatedFilters.filterGroups.first
          XCTAssertTrue(updated?.filters.first {
            $0.id == filterItemsSingle[2].id
          }?.selected ?? false)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  func testApplyFilters_WhenFiltersHaveZeroSelections_ThenEmitsFilterApplyResult() async {
    // Given
    let expectedFilters = filtersWithMultipleSelectionNoSelection
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.applyFilters(sortOrder: .ascending)

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterApplyResult:
        XCTAssertTrue(true)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  func testApplySearch_WhenInvalidSearchQuery_ThenEmitsFilterListEmptyResult() async {
    // Given
    let expectedFilters = filtersWithMultipleSelectionAllSelected
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.applySearch(query: "invalid_search")

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterApplyResult(let filteredList, _, _):
        XCTAssertTrue(filteredList.items.isEmpty)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  func testApplySearch_WhenQueryIsProvided_ThenEmitsFilterApplyResult() async {
    // Given
    let expectedFilters = filtersWithMultipleSelectionAllSelected
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.applySearch(query: "secondary text")

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterApplyResult(let filterableList, _, _):
        XCTAssertEqual(filterableList.items.count, 1)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  func testApplySearch_WhenTheQueryHasSpacesAroundIt_ThenTheyAreIgnored() async {
    // Given
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()
    await filterValidator.initializeValidator(
      filters: filtersWithMultipleSelectionAllSelected,
      filterableList: filterableList
    )

    // When
    await filterValidator.applySearch(query: "  secondary text \n")

    // Then
    guard case .success(.filterApplyResult(let filteredList, _, _)) = await stream.next() else {
      return XCTFail("Expected the filtered list")
    }
    XCTAssertEqual(filteredList.items.count, 1)
  }

  func testUpdateSortOrder_WhenUpdateSortOrderIsCalled_ThenFilterUpdateResultIsEmitted() async {
    // Given
    let expectedFilters = filtersWithSingleSelection
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.updateSortOrder(sortOrder: .descending)

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterUpdateResult(let updatedFilters):
        XCTAssertEqual(updatedFilters.sortOrder, .descending)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  func testResetFilters_WhenResetFiltersIsCalled_ThenFiltersReset() async {
    // Given
    let expectedFilters = filtersWithMultipleSelection
    let expectedFilterableList = filterableList

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )
    await filterValidator.updateFilter(
      filterGroupId: multipleSelectionGroup.id,
      filterId: filterItemsMultiple[2].id
    )

    await filterValidator.applyFilters(sortOrder: .ascending)

    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    await filterValidator.resetFilters()

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterApplyResult(_, let updatedFilters, _):
        XCTAssertEqual(updatedFilters.filterGroups.count, expectedFilters.filterGroups.count)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  func testRevertFilters_WhenRevertFilterIsCalled_ThenFiltersResetToPreviousState() async {
    // Given
    let expectedFilters = filtersWithMultipleSelection
    let expectedFilterableList = filterableList

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )
    await filterValidator.updateFilter(
      filterGroupId: multipleSelectionGroup.id,
      filterId: filterItemsMultiple[2].id
    )

    await filterValidator.applyFilters(sortOrder: .ascending)

    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()
    
    await filterValidator.revertFilters()

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterUpdateResult(let updatedFilters):
        XCTAssertEqual(updatedFilters.filterGroups.count, expectedFilters.filterGroups.count)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  func testApplyFilters_WhenReversibleWithMultipleSelection_ThenFilterApplyResultIsEmitted() async {
    // Given
    let expectedFilters = filtersWithReversibleMultipleSelection
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.applyFilters(sortOrder: .ascending)

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterApplyResult(_, let updatedFilters, _):
        XCTAssertEqual(updatedFilters.filterGroups.count, expectedFilters.filterGroups.count)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  /// 1. The user applies another date range.
  /// 2. The user returns to the full range, at another time of its days.
  ///
  /// Expected result: only the first counts as a filter.
  func testApplyFilters_WhenTheDatesAreChosen_ThenTheyCountUntilTheyAreTheFullRangeAgain() async {
    // Given
    let filters = dateRangeFilters(from: 100_000, to: 900_000)
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()
    await filterValidator.initializeValidator(filters: filters, filterableList: filterableList)

    // When
    await filterValidator.applyFilters(sortOrder: .ascending)
    let untouched = await hasDefaultFilters(in: &stream)
    await chooseDates(from: 300_000, to: 900_000)
    let laterStart = await hasDefaultFilters(in: &stream)
    await chooseDates(from: 100_000, to: 700_000)
    let earlierEnd = await hasDefaultFilters(in: &stream)
    await chooseDates(from: 100_060, to: 900_060)
    let fullRange = await hasDefaultFilters(in: &stream)

    // Then
    XCTAssertEqual([untouched, laterStart, earlierEnd, fullRange], [true, false, false, true])
  }

  func testApplySearch_WhenTheListHasBeenEmptied_ThenItsOldItemsDoNotComeBack() async {
    // Given
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()
    await filterValidator.initializeValidator(
      filters: filtersWithMultipleSelectionAllSelected,
      filterableList: filterableList
    )
    await filterValidator.applySearch(query: "PID")
    let before = await stream.next()

    // When
    await filterValidator.initializeValidator(filters: .emptyFilters(), filterableList: FilterableList(items: []))
    await filterValidator.applySearch(query: "PID")
    let after = await stream.next()

    // Then
    guard
      case .success(.filterApplyResult(let listBefore, _, _)) = before,
      case .success(.filterApplyResult(let listAfter, let filtersAfter, let hasDefaultFilters)) = after
    else {
      return XCTFail("Expected the lists, got \(String(describing: before)) and \(String(describing: after))")
    }
    XCTAssertFalse(listBefore.items.isEmpty)
    XCTAssertTrue(listAfter.items.isEmpty)
    XCTAssertTrue(filtersAfter.isEmpty)
    XCTAssertTrue(hasDefaultFilters)
  }

  func testApplyFilters_WhenReversibleWithSingleSelection_ThenFilterApplyResultIsEmitted() async {
    // Given
    let expectedFilters = filtersWithReversibleSingleSelection
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.applyFilters(sortOrder: .ascending)

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterApplyResult(_, let updatedFilters, _):
        XCTAssertEqual(updatedFilters.filterGroups.count, expectedFilters.filterGroups.count)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  func testUpdateFilters_WhenCalledAppliedFiltersWithReversibleSelection_ThenEmitsCorrectFilterUpdate() async {
    // Given
    let expectedFilters = filtersWithReversibleSingleSelection
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.updateFilter(
      filterGroupId: reversibleSelectionGroup.id,
      filterId: filterItemsSingle[2].id
    )

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterUpdateResult(let updatedFilters):
          let updated = updatedFilters.filterGroups.first
          XCTAssertTrue(updated?.filters.first {
            $0.id == filterItemsSingle[2].id
          }?.selected ?? false)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  func testUpdateFilters_WhenCalledAppliedFiltersWithReversibleMultiSelection_ThenEmitsCorrectFilterUpdate() async {
    // Given
    let expectedFilters = filtersWithReversibleMultipleSelection
    let expectedFilterableList = filterableList
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(
      filters: expectedFilters,
      filterableList: expectedFilterableList
    )

    await filterValidator.updateFilter(
      filterGroupId: reversibleSelectionGroup.id,
      filterId: filterItemsSingle[2].id
    )

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(let result):
      switch result {
      case .filterUpdateResult(let updatedFilters):
          let updated = updatedFilters.filterGroups.first
          XCTAssertTrue(updated?.filters.first {
            $0.id == filterItemsSingle[2].id
          }?.selected ?? false)
      default:
        XCTFail("Unexpected result type received: \(result)")
      }
    case .completion:
      XCTFail("Expected a filter update result but received completion.")
    }
  }

  /// A `SingleSelectionFilterGroup` whose every filter is unselected: `applySingleSelectionFilter` falls through to return `.init(items: [])`.
  func testApplyFilters_WhenSingleSelectionGroupHasNoSelectedFilter_ThenEmitsEmptyList() async {
    // Given
    let unselectedFilters: [FilterItem] = [
      FilterItem(id: "1", name: "PID", selected: false,
                 filterableAction: Filter<TestAttributes>(predicate: { $0.name == $1.name })),
      FilterItem(id: "2", name: "mDL", selected: false,
                 filterableAction: Filter<TestAttributes>(predicate: { $0.name == $1.name }))
    ]
    let group = SingleSelectionFilterGroup(
      id: "single_no_selection",
      name: "Empty Single Selection",
      filters: unselectedFilters,
      filterType: .other
    )
    let filters = Filters(filterGroups: [group], sortOrder: .ascending)
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(filters: filters, filterableList: filterableList)
    await filterValidator.applyFilters(sortOrder: .ascending)

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(.filterApplyResult(let filteredList, _, _)):
      XCTAssertTrue(filteredList.items.isEmpty)
    default:
      XCTFail("Unexpected result: \(partial)")
    }
  }

  /// A `ReversibleSingleSelectionFilterGroup` with everything unselected: `applyReversibleSingleSelectionFilter` returns the original list unchanged.
  func testApplyFilters_WhenReversibleSingleSelectionHasNoSelectedFilter_ThenReturnsOriginalList() async {
    // Given
    let unselectedFilters: [FilterItem] = [
      FilterItem(id: "1", name: "PID", selected: false,
                 filterableAction: Filter<TestAttributes>(predicate: { $0.name == $1.name })),
      FilterItem(id: "2", name: "mDL", selected: false,
                 filterableAction: Filter<TestAttributes>(predicate: { $0.name == $1.name }))
    ]
    let group = ReversibleSingleSelectionFilterGroup(
      id: "rev_single_none",
      name: "Reversible Single Empty",
      filters: unselectedFilters,
      filterType: .other
    )
    let filters = Filters(filterGroups: [group], sortOrder: .ascending)
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(filters: filters, filterableList: filterableList)
    await filterValidator.applyFilters(sortOrder: .ascending)

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(.filterApplyResult(let filteredList, _, _)):
      XCTAssertEqual(filteredList.items.count, filterableList.items.count)
    default:
      XCTFail("Unexpected result: \(partial)")
    }
  }

  /// A `ReversibleMultipleSelectionFilterGroup` with everything unselected: `applyReversibleMultipleSelectionFilter` returns the original list unchanged.
  func testApplyFilters_WhenReversibleMultipleSelectionHasNoSelectedFilter_ThenReturnsOriginalList() async {
    // Given
    let group = ReversibleMultipleSelectionFilterGroup(
      id: "rev_multi_none",
      name: "Reversible Multi Empty",
      filters: filterItemsMultipleNoSelections,
      filterableAction: FilterMultipleAction<TestAttributes>(predicate: { $1.name == $0.name }),
      filterType: .other
    )
    let filters = Filters(filterGroups: [group], sortOrder: .ascending)
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(filters: filters, filterableList: filterableList)
    await filterValidator.applyFilters(sortOrder: .ascending)

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(.filterApplyResult(let filteredList, _, _)):
      XCTAssertEqual(filteredList.items.count, filterableList.items.count)
    default:
      XCTFail("Unexpected result: \(partial)")
    }
  }

  func testInitializeValidator_WhenTheListIsLoadedAgain_ThenAClearedReversibleSelectionStaysCleared() async {
    // When
    let selection = await selectionAfterRefresh(of: filtersWithReversibleSingleSelection, picking: "1")

    // Then
    XCTAssertEqual(selection, [])
  }

  func testInitializeValidator_WhenTheListIsLoadedAgain_ThenAReversibleMultipleSelectionStays() async {
    // When
    let selection = await selectionAfterRefresh(of: filtersWithReversibleMultipleSelection, picking: "1")

    // Then
    XCTAssertEqual(selection, ["1", "2", "3"])
  }

  func testInitializeValidator_WhenTheUserChoseADateRange_ThenLoadingTheListAgainKeepsIt() async {
    // Given
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()
    await filterValidator.initializeValidator(
      filters: dateRangeFilters(from: 100_000, to: 500_000),
      filterableList: filterableList
    )
    await filterValidator.updateDateFilters(
      filterGroupId: FilterIds.FILTER_BY_TRANSACTION_DATE_GROUP_ID,
      filterId: FilterIds.FILTER_BY_TRANSACTION_DATE_RANGE,
      startDate: Date(timeIntervalSince1970: 200_000),
      endDate: Date(timeIntervalSince1970: 300_000)
    )
    await filterValidator.applyFilters(sortOrder: .ascending)

    // When
    await filterValidator.initializeValidator(
      filters: dateRangeFilters(from: 100_000, to: 900_000),
      filterableList: filterableList
    )
    await filterValidator.applyFilters(sortOrder: .ascending)

    // Then
    let filters = await newestAppliedFilters(in: &stream)
    XCTAssertEqual(filters?.first?.startDate, Date(timeIntervalSince1970: 200_000))
    XCTAssertEqual(filters?.first?.endDate, Date(timeIntervalSince1970: 300_000))
  }

  func testInitializeValidator_WhenTheUserChoseNoDateRange_ThenLoadingTheListAgainFollowsTheNewDates() async {
    // Given
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()
    await filterValidator.initializeValidator(
      filters: dateRangeFilters(from: 100_000, to: 500_000),
      filterableList: filterableList
    )
    await filterValidator.applyFilters(sortOrder: .ascending)

    // When
    await filterValidator.initializeValidator(
      filters: dateRangeFilters(from: 100_000, to: 900_000),
      filterableList: filterableList
    )
    await filterValidator.applyFilters(sortOrder: .ascending)

    // Then
    let filters = await newestAppliedFilters(in: &stream)
    XCTAssertEqual(filters?.first?.endDate, Date(timeIntervalSince1970: 900_000))
  }

  /// The full range, chosen by hand at another time of its days.
  func testInitializeValidator_WhenTheUserChoseTheFullRange_ThenLoadingTheListAgainFollowsTheNewDates() async {
    // Given
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()
    await filterValidator.initializeValidator(
      filters: dateRangeFilters(from: 100_000, to: 500_000),
      filterableList: filterableList
    )
    await chooseDates(from: 100_060, to: 500_060)

    // When
    await filterValidator.initializeValidator(
      filters: dateRangeFilters(from: 100_000, to: 900_000),
      filterableList: filterableList
    )
    await filterValidator.applyFilters(sortOrder: .ascending)

    // Then
    let filters = await newestAppliedFilters(in: &stream)
    XCTAssertEqual(filters?.first?.endDate, Date(timeIntervalSince1970: 900_000))
  }

  /// A `SingleSelectionFilterGroup` containing the date-range filter id: `updateDateFilters` must set `startDate` and `endDate` on the matching filter rather than toggling its selected flag.
  func testUpdateDateFilters_WhenFilterIdMatchesTransactionDateRange_ThenStartAndEndDatesAreSet() async {
    // Given
    let start = Date(timeIntervalSince1970: 1_000_000)
    let end = Date(timeIntervalSince1970: 2_000_000)
    let dateRangeFilter = FilterItem(
      id: FilterIds.FILTER_BY_TRANSACTION_DATE_RANGE,
      name: "Date Range",
      selected: false,
      filterableAction: Filter<TestAttributes>(predicate: { _, _ in true })
    )
    let group = SingleSelectionFilterGroup(
      id: FilterIds.FILTER_BY_TRANSACTION_DATE_GROUP_ID,
      name: "Date Group",
      filters: [dateRangeFilter],
      filterType: .other
    )
    let filters = Filters(filterGroups: [group], sortOrder: .ascending)
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()

    // When
    await filterValidator.initializeValidator(filters: filters, filterableList: filterableList)
    await filterValidator.updateDateFilters(
      filterGroupId: group.id,
      filterId: FilterIds.FILTER_BY_TRANSACTION_DATE_RANGE,
      startDate: start,
      endDate: end
    )

    guard let partial = await stream.next() else {
      return XCTFail("Expected a .success but got no events")
    }

    // Then
    switch partial {
    case .success(.filterUpdateResult(let updatedFilters)):
      let updatedFilter = updatedFilters.filterGroups.first?.filters.first {
        $0.id == FilterIds.FILTER_BY_TRANSACTION_DATE_RANGE
      }
      XCTAssertEqual(updatedFilter?.startDate, start)
      XCTAssertEqual(updatedFilter?.endDate, end)
    default:
      XCTFail("Unexpected result: \(partial)")
    }
  }
}

private extension TestFilterValidator {

  /// The selected filters after the user picks `filterId` and the list is then loaded again with its default filters.
  func selectionAfterRefresh(of filters: Filters, picking filterId: String) async -> [String]? {
    var stream = filterValidator.getFilterResultStream().makeAsyncIterator()
    await filterValidator.initializeValidator(filters: filters, filterableList: filterableList)
    await filterValidator.updateFilter(filterGroupId: filters.filterGroups[0].id, filterId: filterId)
    await filterValidator.applyFilters(sortOrder: .ascending)
    await filterValidator.initializeValidator(filters: filters, filterableList: filterableList)
    await filterValidator.applyFilters(sortOrder: .ascending)
    return await newestAppliedFilters(in: &stream)?.filter(\.selected).map(\.id)
  }

  /// The filters of the first group in the newest event, the only one that the stream keeps.
  func newestAppliedFilters(
    in stream: inout AsyncStream<FilterResultPartialState>.Iterator
  ) async -> [FilterItem]? {
    let newest = await stream.next()
    guard case .success(.filterApplyResult(_, let filters, _)) = newest else {
      XCTFail("Expected the applied filters, got \(String(describing: newest))")
      return nil
    }
    return filters.filterGroups.first?.filters
  }

  func chooseDates(from start: TimeInterval, to end: TimeInterval) async {
    await filterValidator.updateDateFilters(
      filterGroupId: FilterIds.FILTER_BY_TRANSACTION_DATE_GROUP_ID,
      filterId: FilterIds.FILTER_BY_TRANSACTION_DATE_RANGE,
      startDate: Date(timeIntervalSince1970: start),
      endDate: Date(timeIntervalSince1970: end)
    )
    await filterValidator.applyFilters(sortOrder: .ascending)
  }

  /// Of the newest event, the only one that the stream keeps.
  func hasDefaultFilters(in stream: inout AsyncStream<FilterResultPartialState>.Iterator) async -> Bool? {
    guard case .success(.filterApplyResult(_, _, let hasDefaultFilters)) = await stream.next() else { return nil }
    return hasDefaultFilters
  }

  /// The date filter of the history, whose default range runs from the oldest entry to the newest.
  func dateRangeFilters(from start: TimeInterval, to end: TimeInterval) -> Filters {
    let dateRange = FilterItem(
      id: FilterIds.FILTER_BY_TRANSACTION_DATE_RANGE,
      name: "Date Range",
      selected: true,
      isDefault: true,
      startDate: Date(timeIntervalSince1970: start),
      endDate: Date(timeIntervalSince1970: end),
      filterableAction: Filter<TestAttributes>(predicate: { _, _ in true })
    )
    let group = SingleSelectionFilterGroup(
      id: FilterIds.FILTER_BY_TRANSACTION_DATE_GROUP_ID,
      name: "Date Group",
      filters: [dateRange],
      filterType: .other
    )
    return Filters(filterGroups: [group], sortOrder: .ascending)
  }
}
