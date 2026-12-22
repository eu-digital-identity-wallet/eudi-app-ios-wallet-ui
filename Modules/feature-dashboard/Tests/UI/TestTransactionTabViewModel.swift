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
    XCTAssertTrue(viewModel.viewState.transactions.isEmpty)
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
  func makeViewModel() -> TransactionTabViewModel<MockRouterHost> {
    TransactionTabViewModel(router: MockRouterHost(), interactor: interactor, onUpdateToolbar: { _, _ in })
  }

  @MainActor
  func waitUntil(seconds: TimeInterval = 1, _ condition: () -> Bool) async {
    for _ in 0..<Int(seconds / 0.02) where !condition() {
      try? await Task.sleep(seconds: 0.02)
    }
  }
}
