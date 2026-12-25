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
      when(mock.updateLists(filterableList: any(), minStartDate: any(), maxEndDate: any())).thenDoNothing()
      when(mock.applyFilters()).thenDoNothing()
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
      when(mock.fetchTransactions()).thenReturn(.failure(error), .noTransactions)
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
  func testFetch_WhenTheHistoryIsEmpty_ThenShowsNoError() async {
    // Given
    stub(interactor) { mock in
      when(mock.fetchTransactions()).thenReturn(.noTransactions)
    }
    let viewModel = makeViewModel()

    // When
    viewModel.onAppear()
    await waitUntil { !viewModel.viewState.isLoading }

    // Then
    XCTAssertNil(viewModel.viewState.error)
    XCTAssertTrue(viewModel.viewState.sections.isEmpty)
    XCTAssertEqual(viewModel.viewState.lifecycle, .active)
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

  @MainActor
  func testHandleDayChange_WhenTheHistoryIsShown_ThenItIsReadAgainAndTheFiltersStay() async {
    // Given
    stubHistory()
    let viewModel = makeViewModel()
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // When
    viewModel.handleDayChange()
    try? await Task.sleep(seconds: 0.2)

    // Then
    verify(interactor, times(2)).fetchTransactions()
    verify(interactor, times(1)).initializeFilters(filterableList: any(), minStartDate: any(), maxEndDate: any())
    verify(interactor, times(1)).updateLists(filterableList: any(), minStartDate: any(), maxEndDate: any())
  }

  /// The history is read again anyway when its tab is shown, and an open filter sheet must not change.
  @MainActor
  func testHandleDayChange_WhenTheTabIsHiddenOrTheFiltersAreOpen_ThenTheHistoryIsNotRead() async {
    // Given
    stubHistory()
    let viewModel = makeViewModel()
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()

    // When
    viewModel.handleDayChange()
    viewModel.isFilterModalShowing = false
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
