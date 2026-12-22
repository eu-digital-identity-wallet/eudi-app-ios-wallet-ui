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
@testable import feature_dashboard
@testable import logic_test
@testable import feature_test

final class TestTransactionDetailsViewModel: EudiTest {

  private var interactor: MockTransactionDetailsInteractor!

  override func setUp() {
    super.setUp()
    interactor = MockTransactionDetailsInteractor()
  }

  override func tearDown() {
    interactor = nil
    super.tearDown()
  }

  @MainActor
  func testGetTransactionDetails_WhenTheyCannotBeRead_ThenShowsTheErrorAndTryAgainReadsThemAgain() async {
    // Given
    let error = WalletCoreError.unableToFetchTransactionLog
    let details = TransactionDetailsUiModel.mock()
    stub(interactor) { mock in
      when(mock.getTransactionDetails(transactionId: any()))
        .thenReturn(.failure(error: error), .success(transactionDetailsUi: details))
    }
    let viewModel = TransactionDetailsViewModel(
      router: MockRouterHost(),
      interactor: interactor,
      transactionId: "1"
    )

    // When
    await viewModel.getTransactionDetails()

    // Then
    XCTAssertFalse(viewModel.viewState.isLoading)
    XCTAssertEqual(viewModel.viewState.error?.description, .custom(error.errorMessage))

    // When
    viewModel.viewState.error?.action?()
    await waitUntil { viewModel.viewState.error == nil && !viewModel.viewState.isLoading }

    // Then
    XCTAssertNil(viewModel.viewState.error)
    XCTAssertFalse(viewModel.viewState.isLoading)
    verify(interactor, times(2)).getTransactionDetails(transactionId: "1")
  }
}

private extension TestTransactionDetailsViewModel {

  @MainActor
  func waitUntil(seconds: TimeInterval = 1, _ condition: () -> Bool) async {
    for _ in 0..<Int(seconds / 0.02) where !condition() {
      try? await Task.sleep(seconds: 0.02)
    }
  }
}
