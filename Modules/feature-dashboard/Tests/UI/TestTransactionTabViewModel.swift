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
@testable import logic_core
@testable import logic_resources
@testable import logic_ui
@testable import logic_business
@testable import feature_dashboard
@testable import logic_test
@testable import feature_test

final class TestTransactionTabViewModel: EudiTest {

  private var interactor: MockTransactionTabInteractor!
  private var filterResults: AsyncStream<TransactionFiltersPartialState>.Continuation!

  override func setUp() {
    super.setUp()
    interactor = MockTransactionTabInteractor()
    let (stream, continuation) = AsyncStream.makeStream(of: TransactionFiltersPartialState.self)
    filterResults = continuation
    stub(interactor) { mock in
      when(mock.onFilterChangeState()).thenReturn(stream)
      when(mock.initializeFilters(filterableList: any(), minStartDate: any(), maxEndDate: any())).thenDoNothing()
      when(mock.applyFilters()).thenDoNothing()
      when(mock.revertFilters()).thenDoNothing()
    }
  }

  override func tearDown() {
    filterResults.finish()
    filterResults = nil
    interactor = nil
    super.tearDown()
  }

  @MainActor
  func testFetch_WhenTheHistoryCannotBeRead_ThenShowsTheErrorAndTryAgainReadsItAgain() async {
    // Given
    let error = WalletCoreError.unableToFetchTransactionLog
    stub(interactor) { mock in
      when(mock.fetchTransactions()).thenReturn(
        .failure(error),
        .success(filterableList: FilterableList(items: []), minStartDate: Date(), maxEndDate: Date())
      )
    }
    let viewModel = makeViewModel()

    // When
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.error != nil }

    // Then
    XCTAssertEqual(viewModel.viewState.error?.description, .custom(error.errorMessage))
    XCTAssertFalse(viewModel.viewState.isLoading)

    // When
    viewModel.viewState.error?.action?()

    // Then
    XCTAssertNil(viewModel.viewState.error)
    XCTAssertTrue(viewModel.viewState.isLoading)
    await waitUntil { !viewModel.viewState.isLoading }
    XCTAssertNil(viewModel.viewState.error)
    verify(interactor, times(2)).fetchTransactions()
  }

  @MainActor
  func testFetch_WhenTheHistoryIsEmpty_ThenShowsNoErrorAndTheFiltersGetTheEmptyList() async {
    // Given
    stubHistory()
    let viewModel = makeViewModel()

    // When
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertNil(viewModel.viewState.error)
    XCTAssertFalse(viewModel.viewState.isLoading)
    XCTAssertTrue(viewModel.viewState.sections.isEmpty)
    XCTAssertEqual(viewModel.viewState.lifecycle, .active)
    verify(interactor).initializeFilters(
      filterableList: equal(to: FilterableList(items: [])),
      minStartDate: any(),
      maxEndDate: any()
    )
    verify(interactor).applyFilters()
  }

  @MainActor
  func testOnAppear_WhenTheHistoryCanBeReadAgain_ThenTheErrorIsGone() async {
    // Given
    stub(interactor) { mock in
      when(mock.fetchTransactions()).thenReturn(
        .failure(WalletCoreError.unableToFetchTransactionLog),
        .success(filterableList: FilterableList(items: []), minStartDate: Date(), maxEndDate: Date())
      )
    }
    let viewModel = makeViewModel()
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.error != nil }

    // When
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.error == nil }

    // Then
    XCTAssertNil(viewModel.viewState.error)
    XCTAssertEqual(viewModel.viewState.lifecycle, .active)
  }

  @MainActor
  func testFetch_WhenTheErrorIsClosed_ThenTheListReturns() async {
    // Given
    stub(interactor) { mock in
      when(mock.fetchTransactions()).thenReturn(.failure(WalletCoreError.unableToFetchTransactionLog))
    }
    let viewModel = makeViewModel()
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.error != nil }

    // When
    viewModel.viewState.error?.cancelAction()

    // Then
    XCTAssertNil(viewModel.viewState.error)
    verify(interactor, times(1)).fetchTransactions()
  }

  /// 1. A load of the history starts.
  /// 2. A second one starts, and ends before the first.
  ///
  /// Expected result: the history of the second load stays on screen.
  @MainActor
  func testFetch_WhenAnOlderLoadEndsLast_ThenOnlyTheNewerHistoryIsShown() async {
    // Given
    let older = HeldCall()
    let newer = HeldCall()
    let heldInteractor = StubTransactionTabInteractor(loads: [(older, date(day: 1)), (newer, date(day: 2))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.fetch()
    await older.waitUntilReached()
    viewModel.fetch()
    await newer.waitUntilReached()

    // When
    await newer.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    await older.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    let shownHistories = await heldInteractor.shownHistories
    XCTAssertEqual(shownHistories, [date(day: 2)])
    XCTAssertEqual(viewModel.viewState.minStartDate, date(day: 2))
  }

  /// The tab counts as active only once it is back on screen.
  @MainActor
  func testOnDisappear_WhenALoadIsRunning_ThenItsHistoryIsNotShownAndTheTabStaysPaused() async {
    // Given
    let load = HeldCall()
    let heldInteractor = StubTransactionTabInteractor(loads: [(load, date(day: 1))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await load.waitUntilReached()

    // When
    viewModel.onDisappear()
    await load.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    let shownHistories = await heldInteractor.shownHistories
    XCTAssertEqual(shownHistories, [])
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabNotActivePaused)
    XCTAssertNil(viewModel.viewState.error)
  }

  /// The history was read, but the filters aren't applied to it yet.
  @MainActor
  func testOnDisappear_WhenTheFiltersAreBeingApplied_ThenTheTabStaysPaused() async {
    // Given
    let filtering = HeldCall()
    let viewModel = makeViewModel(interactor: StubTransactionTabInteractor(filtering: filtering))
    viewModel.onAppear()
    await filtering.waitUntilReached()

    // When
    viewModel.onDisappear()
    await filtering.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabNotActivePaused)
  }

  /// A stopped load may end in an error of its own, which is not one the user has to know about.
  @MainActor
  func testOnDisappear_WhenTheStoppedLoadFails_ThenNoErrorIsShown() async {
    // Given
    let load = HeldCall()
    let failingInteractor = StubTransactionTabInteractor(loads: [(load, date(day: 1))], loadFails: true)
    let viewModel = makeViewModel(interactor: failingInteractor)
    viewModel.onAppear()
    await load.waitUntilReached()

    // When
    viewModel.onDisappear()
    await load.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertNil(viewModel.viewState.error)
  }

  @MainActor
  func testSetPhase_WhenTheAppReturnsFromTheBackground_ThenTheHistoryIsReadAgain() async {
    // Given
    stubHistory()
    let viewModel = makeViewModel()
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // When
    viewModel.setPhase(with: .background)
    viewModel.handleDayChange()

    // Then
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabActivePaused)

    // When
    viewModel.setPhase(with: .active)
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(viewModel.viewState.lifecycle, .active)
    verify(interactor, times(2)).fetchTransactions()
  }

  @MainActor
  func testSetPhase_WhenTheAppLeavesDuringALoad_ThenTheHistoryIsReadAgainOnReturn() async {
    // Given
    let stopped = HeldCall()
    let repeated = HeldCall()
    let heldInteractor = StubTransactionTabInteractor(loads: [(stopped, date(day: 1)), (repeated, date(day: 2))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await stopped.waitUntilReached()

    // When
    viewModel.setPhase(with: .background)
    await stopped.end()
    try? await Task.sleep(seconds: 0.2)
    viewModel.setPhase(with: .active)
    await repeated.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    let shownHistories = await heldInteractor.shownHistories
    XCTAssertEqual(shownHistories, [date(day: 2)])
  }

  /// 1. The user leaves the app while another screen covers the tab.
  /// 2. That screen closes in the background, which brings the tab back on screen.
  ///
  /// Expected result: the history is read only when the user returns.
  @MainActor
  func testOnAppear_WhenTheAppIsInTheBackground_ThenTheHistoryIsReadOnReturn() async {
    // Given
    let heldInteractor = StubTransactionTabInteractor()
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.onDisappear()
    viewModel.setPhase(with: .background)

    // When
    viewModel.onAppear()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchTransactions", "applyFilters"])

    // When
    viewModel.setPhase(with: .active)
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(
      heldInteractor.calls.entries,
      ["fetchTransactions", "applyFilters", "fetchTransactions", "applyFilters"]
    )
  }

  /// The user leaves the app while another tab is open.
  @MainActor
  func testSetPhase_WhenTheTabIsHidden_ThenTheHistoryIsNotReadOnReturn() async {
    // Given
    let heldInteractor = StubTransactionTabInteractor()
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.onDisappear()

    // When
    viewModel.setPhase(with: .background)
    viewModel.setPhase(with: .active)
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabNotActivePaused)
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchTransactions", "applyFilters"])
  }

  /// 1. The user returns to the app, which starts a load.
  /// 2. The user opens Control Center and closes it before the load ends.
  /// 3. The user does the same once the history is shown.
  ///
  /// Expected result: the history is read once after the return.
  @MainActor
  func testSetPhase_WhenControlCenterClosesAfterTheReturn_ThenTheHistoryIsNotReadAgain() async {
    // Given
    let first = HeldCall()
    let second = HeldCall()
    let heldInteractor = StubTransactionTabInteractor(loads: [(first, date(day: 1)), (second, date(day: 2))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await first.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.setPhase(with: .background)
    viewModel.setPhase(with: .active)
    await second.waitUntilReached()

    // When
    viewModel.setPhase(with: .inactive)
    viewModel.setPhase(with: .active)
    await second.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.setPhase(with: .inactive)
    viewModel.setPhase(with: .active)
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(
      heldInteractor.calls.entries,
      ["fetchTransactions", "applyFilters", "fetchTransactions", "applyFilters"]
    )
  }

  @MainActor
  func testHandleDayChange_WhenTheLastLoadFailed_ThenTheHistoryIsReadAgain() async {
    // Given
    stub(interactor) { mock in
      when(mock.fetchTransactions()).thenReturn(.failure(WalletCoreError.unableToFetchTransactionLog))
    }
    let viewModel = makeViewModel()
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.error != nil }
    stubHistory()

    // When
    viewModel.handleDayChange()
    await waitUntil { viewModel.viewState.error == nil }

    // Then
    XCTAssertNil(viewModel.viewState.error)
    verify(interactor, times(2)).fetchTransactions()
  }

  @MainActor
  func testSetPhase_WhenTheLastLoadFailed_ThenTheHistoryIsReadAgainOnReturn() async {
    // Given
    stub(interactor) { mock in
      when(mock.fetchTransactions()).thenReturn(.failure(WalletCoreError.unableToFetchTransactionLog))
    }
    let viewModel = makeViewModel()
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.error != nil }
    stubHistory()

    // When
    viewModel.setPhase(with: .background)
    viewModel.setPhase(with: .active)
    await waitUntil { viewModel.viewState.error == nil }

    // Then
    XCTAssertNil(viewModel.viewState.error)
    verify(interactor, times(2)).fetchTransactions()
  }

  /// A party that is new to the history has no filter yet, and its entries would stay hidden.
  @MainActor
  func testHandleDayChange_WhenTheHistoryIsShown_ThenItIsReadAgainWithTheFiltersForIt() async {
    // Given
    stubHistory()
    let loads = recordLoads()
    let viewModel = makeViewModel()
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // When
    viewModel.handleDayChange()
    await waitUntil { loads.entries.count == 2 }

    // Then
    verify(interactor, times(2)).fetchTransactions()
    verify(interactor, times(2)).initializeFilters(filterableList: any(), minStartDate: any(), maxEndDate: any())
  }

  /// 1. The user chooses filters and leaves the app before the choice is applied.
  /// 2. The user returns, and the day changes.
  /// 3. The user closes the sheet without applying the choice.
  ///
  /// Expected result: the history is read again once, after the sheet was closed.
  @MainActor
  func testSetPhase_WhenTheFiltersAreOpen_ThenTheHistoryWaitsForTheSheetToClose() async {
    // Given
    stubHistory()
    let viewModel = makeViewModel()
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()

    // When
    viewModel.setPhase(with: .background)
    viewModel.setPhase(with: .active)
    viewModel.handleDayChange()
    try? await Task.sleep(seconds: 0.2)

    // Then
    verify(interactor, times(1)).fetchTransactions()
    verify(interactor, times(1)).applyFilters()

    // When
    viewModel.isFilterModalShowing = false
    viewModel.onFiltersDismissed()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(viewModel.viewState.lifecycle, .active)
    verify(interactor, times(2)).fetchTransactions()
    verify(interactor, times(2)).applyFilters()
  }

  @MainActor
  func testApplyFilters_WhenTheSheetCloses_ThenTheHistoryIsReadOnce() async {
    // Given
    stubHistory()
    let loads = recordLoads()
    let viewModel = makeViewModel()
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()

    // When
    viewModel.applyFilters()
    viewModel.onFiltersDismissed()
    await waitUntil { loads.entries.count == 3 }
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertFalse(viewModel.isFilterModalShowing)
    verify(interactor, times(2)).fetchTransactions()

    // When
    viewModel.showFilters()
    viewModel.isFilterModalShowing = false
    viewModel.onFiltersDismissed()
    await waitUntil { loads.entries.count == 4 }

    // Then
    verify(interactor, times(3)).fetchTransactions()
  }

  @MainActor
  func testHandleDayChange_WhenTheFirstLoadIsRunning_ThenTheHistoryIsReadAgain() async {
    // Given
    let yesterday = HeldCall()
    let today = HeldCall()
    let heldInteractor = StubTransactionTabInteractor(loads: [(yesterday, date(day: 1)), (today, date(day: 2))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await yesterday.waitUntilReached()

    // When
    viewModel.handleDayChange()
    await yesterday.end()
    await today.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    let shownHistories = await heldInteractor.shownHistories
    XCTAssertEqual(shownHistories, [date(day: 2)])
  }

  @MainActor
  func testOnFiltersDismissed_WhenTheChoiceIsNotConfirmed_ThenItIsDroppedBeforeTheHistoryIsReadAgain() async {
    // Given
    let reverting = HeldCall()
    let heldInteractor = StubTransactionTabInteractor(reverting: reverting)
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()

    // When
    viewModel.isFilterModalShowing = false
    viewModel.onFiltersDismissed()
    await reverting.waitUntilReached()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchTransactions", "applyFilters", "revertFilters"])

    // When
    await reverting.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(
      heldInteractor.calls.entries,
      ["fetchTransactions", "applyFilters", "revertFilters", "fetchTransactions", "applyFilters"]
    )
  }

  @MainActor
  func testOnFiltersDismissed_WhenTheTabIsHiddenMeanwhile_ThenItsHistoryIsNotRead() async {
    // Given
    let reverting = HeldCall()
    let heldInteractor = StubTransactionTabInteractor(reverting: reverting)
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()
    viewModel.isFilterModalShowing = false
    viewModel.onFiltersDismissed()
    await reverting.waitUntilReached()

    // When
    viewModel.onDisappear()
    await reverting.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchTransactions", "applyFilters", "revertFilters"])
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabNotActivePaused)
  }

  /// The day changes while Control Center is open. The app is on screen all the time.
  @MainActor
  func testHandleDayChange_WhenControlCenterIsOpen_ThenTheHistoryIsReadAgain() async {
    // Given
    let heldInteractor = StubTransactionTabInteractor()
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.setPhase(with: .inactive)

    // When
    viewModel.handleDayChange()
    await waitUntil { heldInteractor.calls.entries.count == 4 }

    // Then
    XCTAssertEqual(
      heldInteractor.calls.entries,
      ["fetchTransactions", "applyFilters", "fetchTransactions", "applyFilters"]
    )
  }

  /// 1. The user closes the filters without applying the choice.
  /// 2. The user leaves the app before the choice is dropped.
  ///
  /// Expected result: the history is read only when the user returns.
  @MainActor
  func testOnFiltersDismissed_WhenTheAppLeavesMeanwhile_ThenTheHistoryIsReadOnReturn() async {
    // Given
    let reverting = HeldCall()
    let heldInteractor = StubTransactionTabInteractor(reverting: reverting)
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()
    viewModel.isFilterModalShowing = false
    viewModel.onFiltersDismissed()
    await reverting.waitUntilReached()

    // When
    viewModel.setPhase(with: .background)
    await reverting.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchTransactions", "applyFilters", "revertFilters"])

    // When
    viewModel.setPhase(with: .active)
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(
      heldInteractor.calls.entries,
      ["fetchTransactions", "applyFilters", "revertFilters", "fetchTransactions", "applyFilters"]
    )
  }

  /// 1. The user applies a choice of filters.
  /// 2. The user leaves the app before the choice is applied.
  ///
  /// Expected result: the history is read only when the user returns.
  @MainActor
  func testApplyFilters_WhenTheAppLeavesMeanwhile_ThenTheHistoryIsReadOnReturn() async {
    // Given
    let filtering = HeldCall()
    let heldInteractor = StubTransactionTabInteractor(filtering: filtering)
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await filtering.waitUntilReached()
    viewModel.showFilters()
    viewModel.applyFilters()
    viewModel.onFiltersDismissed()

    // When
    viewModel.setPhase(with: .background)
    await filtering.end()
    await waitUntil { heldInteractor.calls.entries.count == 3 }
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchTransactions", "applyFilters", "applyFilters"])

    // When
    viewModel.setPhase(with: .active)
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(
      heldInteractor.calls.entries,
      ["fetchTransactions", "applyFilters", "applyFilters", "fetchTransactions", "applyFilters"]
    )
  }

  /// 1. The user applies a choice of filters.
  /// 2. The user opens the filters again before the history was read, which stops the load.
  ///
  /// Expected result: the choice was applied all the same.
  @MainActor
  func testApplyFilters_WhenTheNextSheetStopsTheLoad_ThenTheChoiceIsAppliedAllTheSame() async {
    // Given
    let first = HeldCall()
    let second = HeldCall()
    let heldInteractor = StubTransactionTabInteractor(loads: [(first, date(day: 1)), (second, date(day: 2))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await first.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()

    // When
    viewModel.applyFilters()
    viewModel.onFiltersDismissed()
    await second.waitUntilReached()
    viewModel.showFilters()
    await second.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(
      heldInteractor.calls.entries,
      ["fetchTransactions", "applyFilters", "applyFilters", "fetchTransactions"]
    )
  }

  /// The history is read again anyway when its tab is shown.
  @MainActor
  func testHandleDayChange_WhenTheTabIsHidden_ThenTheHistoryIsNotRead() async {
    // Given
    stubHistory()
    let viewModel = makeViewModel()
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // When
    viewModel.onDisappear()
    viewModel.handleDayChange()
    try? await Task.sleep(seconds: 0.2)

    // Then
    verify(interactor, times(1)).fetchTransactions()
  }

  @MainActor
  func testOnFiltersChanged_WhenAResultArrives_ThenTheListShowsItsSectionsInTheirOrder() async {
    // Given
    let viewModel = makeViewModel()
    let row = TransactionTabUIModel(
      id: "1",
      name: "Verifier",
      status: .completed,
      transactionDate: Date(),
      transactionType: .presentation
    )
    let sections = [TransactionCategory.today, .thisWeek, .month(name: "MARCH 2026", order: 1)].map {
      TransactionSectionUIModel(category: $0, transactions: [row])
    }

    // When
    filterResults.yield(.filterApplyResult(sections, [], true))
    await waitUntil { !viewModel.viewState.sections.isEmpty }

    // Then
    XCTAssertEqual(viewModel.viewState.sections, sections)

    // When
    filterResults.yield(.filterApplyResult([], [], false))
    await waitUntil { viewModel.viewState.sections.isEmpty }

    // Then
    XCTAssertTrue(viewModel.viewState.sections.isEmpty)
  }

  @MainActor
  func testOnFiltersChanged_WhenTheTabIsHidden_ThenTheToolbarIsLeftToTheOtherTab() async {
    // Given
    stubHistory()
    var titles: [LocalizableStringKey] = []
    let viewModel = makeViewModel { titles.append($0) }
    let section = TransactionSectionUIModel(category: .today, transactions: [])
    viewModel.onAppear()
    filterResults.yield(.filterApplyResult([section], [], true))
    await waitUntil { !viewModel.viewState.sections.isEmpty }
    let titlesWhileShown = titles

    // When
    viewModel.onDisappear()
    filterResults.yield(.filterApplyResult([], [], true))
    await waitUntil { viewModel.viewState.sections.isEmpty }

    // Then
    XCTAssertEqual(titlesWhileShown, [.historyTitle, .historyTitle])
    XCTAssertEqual(titles, titlesWhileShown)
  }

  @MainActor
  func testDeinit_WhenAnErrorIsShown_ThenTheTabDoesNotStayInMemory() async {
    // Given
    stub(interactor) { mock in
      when(mock.fetchTransactions()).thenReturn(.failure(WalletCoreError.unableToFetchTransactionLog))
    }
    var viewModel: TransactionTabViewModel<MockRouterHost>? = makeViewModel()
    viewModel?.onAppear()
    await waitUntil { viewModel?.viewState.error != nil }
    XCTAssertNotNil(viewModel?.viewState.error)
    weak let releasedViewModel = viewModel

    // When
    viewModel = nil
    await waitUntil { releasedViewModel == nil }

    // Then
    XCTAssertNil(releasedViewModel)
  }

  @MainActor
  func testDeinit_WhenTheTabIsGone_ThenNeitherItNorItsInteractorStaysInMemory() async {
    // Given
    var tabInteractor: TransactionTabInteractorImpl? = TransactionTabInteractorImpl(
      walletKitController: MockWalletKitController(),
      filterValidator: FilterValidatorImpl()
    )
    var viewModel = tabInteractor.map {
      TransactionTabViewModel(router: MockRouterHost(), interactor: $0, onUpdateToolbar: { _, _ in })
    }
    weak let releasedInteractor = tabInteractor
    weak let releasedViewModel = viewModel
    try? await Task.sleep(seconds: 0.1)

    // When
    tabInteractor = nil
    viewModel = nil
    await waitUntil { releasedInteractor == nil }

    // Then
    XCTAssertNil(viewModel)
    XCTAssertNil(releasedViewModel)
    XCTAssertNil(releasedInteractor)
  }
}

private extension TestTransactionTabViewModel {

  @MainActor
  func makeViewModel(
    interactor: TransactionTabInteractor? = nil,
    onTitle: @escaping (LocalizableStringKey) -> Void = { _ in }
  ) -> TransactionTabViewModel<MockRouterHost> {
    TransactionTabViewModel(
      router: MockRouterHost(),
      interactor: interactor ?? self.interactor,
      onUpdateToolbar: { _, title in onTitle(title) }
    )
  }

  func date(day: Int) -> Date {
    Date(timeIntervalSince1970: TimeInterval(day * 24 * 60 * 60))
  }

  /// Applying the filters is the last thing a load asks for.
  func recordLoads() -> RecordingCallLog {
    let loads = RecordingCallLog()
    stub(interactor) { mock in
      when(mock.applyFilters()).then { loads.record("applyFilters") }
    }
    return loads
  }

  func stubHistory() {
    stub(interactor) { mock in
      when(mock.fetchTransactions()).thenReturn(
        .success(filterableList: FilterableList(items: []), minStartDate: Date(), maxEndDate: Date())
      )
    }
  }

  @MainActor
  func waitUntil(seconds: TimeInterval = 1, _ condition: () -> Bool) async {
    for _ in 0..<Int(seconds / 0.02) where !condition() {
      try? await Task.sleep(seconds: 0.02)
    }
  }
}

/// Holds its loads, in their order, its filtering and its reverting. Records its calls, and the histories that reach
/// the filters, each by the date of its first entry.
private actor StubTransactionTabInteractor: TransactionTabInteractor {

  let calls = RecordingCallLog()

  private(set) var shownHistories: [Date] = []

  private let filtering: HeldCall?
  private let reverting: HeldCall?
  private let loadFails: Bool
  private var loads: [(call: HeldCall, startDate: Date)]

  init(
    loads: [(call: HeldCall, startDate: Date)] = [],
    filtering: HeldCall? = nil,
    reverting: HeldCall? = nil,
    loadFails: Bool = false
  ) {
    self.loads = loads
    self.filtering = filtering
    self.reverting = reverting
    self.loadFails = loadFails
  }

  func fetchTransactions() async throws -> TransactionsPartialState {
    calls.record("fetchTransactions")
    var startDate = Date()
    if !loads.isEmpty {
      let load = loads.removeFirst()
      await load.call.hold()
      startDate = load.startDate
    }
    if loadFails { throw WalletCoreError.unableToFetchTransactionLog }
    return .success(filterableList: FilterableList(items: []), minStartDate: startDate, maxEndDate: startDate)
  }

  func initializeFilters(filterableList: FilterableList, minStartDate: Date, maxEndDate: Date) async {
    shownHistories.append(minStartDate)
  }

  func applyFilters() async {
    calls.record("applyFilters")
    await filtering?.hold()
  }

  func onFilterChangeState() async -> AsyncStream<TransactionFiltersPartialState> {
    AsyncStream { $0.finish() }
  }

  func revertFilters() async {
    calls.record("revertFilters")
    await reverting?.hold()
  }

  func updateFilters(sectionID: String, filterID: String) async {}
  func updateDateFilters(sectionID: String, filterID: String, startDate: Date, endDate: Date) async {}
  func applySearch(query: String) async {}
}
