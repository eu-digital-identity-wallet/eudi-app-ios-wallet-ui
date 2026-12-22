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
import logic_business
@testable import logic_ui
@testable import feature_dashboard
@testable import logic_test
@testable import feature_test

final class TestSignDocumentViewModel: EudiTest {

  private let fileUrl = URL(fileURLWithPath: "/document.pdf")

  private var interactor: MockDocumentSignInteractor!

  override func setUp() {
    super.setUp()
    interactor = MockDocumentSignInteractor()
  }

  override func tearDown() {
    interactor = nil
    super.tearDown()
  }

  @MainActor
  func testOnFileSelection_WhenSigningStarts_ThenShowsNoError() async {
    // Given
    let started = expectation(description: "signing started")
    stub(interactor) { mock in
      when(mock.initiateSigning(url: any())).then { _ in
        started.fulfill()
        return .success
      }
    }
    let viewModel = makeViewModel()

    // When
    viewModel.onFileSelection(with: fileUrl)
    await fulfillment(of: [started], timeout: 2)

    // Then
    XCTAssertNil(viewModel.viewState.error)
    verify(interactor).initiateSigning(url: equal(to: fileUrl))
  }

  @MainActor
  func testOnFileSelection_WhenSigningCannotStart_ThenShowsTheErrorAndTryAgainUsesTheSameFile() async {
    // Given
    stub(interactor) { mock in
      when(mock.initiateSigning(url: any())).thenReturn(.failure(RuntimeError.genericError))
    }
    let viewModel = makeViewModel()

    // When
    viewModel.onFileSelection(with: fileUrl)
    await waitUntil { viewModel.viewState.error != nil }

    // Then
    XCTAssertNotNil(viewModel.viewState.error)

    // When
    viewModel.viewState.error?.action?()

    // Then
    XCTAssertNil(viewModel.viewState.error)
    await waitUntil { viewModel.viewState.error != nil }
    verify(interactor, times(2)).initiateSigning(url: equal(to: fileUrl))
  }

  @MainActor
  func testOnFileSelectionFailure_WhenTheErrorIsClosed_ThenTheScreenReturns() {
    // Given
    let viewModel = makeViewModel()

    // When
    viewModel.onFileSelectionFailure()

    // Then
    XCTAssertNotNil(viewModel.viewState.error)
    XCTAssertNil(viewModel.viewState.error?.action)

    // When
    viewModel.viewState.error?.cancelAction()

    // Then
    XCTAssertNil(viewModel.viewState.error)
  }
}

private extension TestSignDocumentViewModel {

  @MainActor
  func makeViewModel() -> SignDocumentViewModel<MockRouterHost> {
    SignDocumentViewModel(router: MockRouterHost(), interactor: interactor)
  }

  @MainActor
  func waitUntil(seconds: TimeInterval = 1, _ condition: () -> Bool) async {
    for _ in 0..<Int(seconds / 0.02) where !condition() {
      try? await Task.sleep(seconds: 0.02)
    }
  }
}
