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
import Cuckoo
@testable import logic_core
@testable import logic_ui
@testable import logic_business
@testable import feature_dashboard
@testable import logic_test
@testable import feature_test

final class TestDashboardViewModel: EudiTest {

  private var interactor: MockDashboardInteractor!
  private var homeTabInteractor: MockHomeTabInteractor!
  private var documentTabInteractor: MockDocumentTabInteractor!
  private var transactionTabInteractor: MockTransactionTabInteractor!
  private var deepLinkController: MockDeepLinkController!

  override func setUp() {
    super.setUp()
    interactor = MockDashboardInteractor()
    homeTabInteractor = MockHomeTabInteractor()
    documentTabInteractor = MockDocumentTabInteractor()
    transactionTabInteractor = MockTransactionTabInteractor()
    deepLinkController = MockDeepLinkController()
    stub(interactor) { mock in
      when(mock.loadDocuments()).thenDoNothing()
      when(mock.reconcileRegistrations()).thenDoNothing()
      when(mock.startWorkers()).thenDoNothing()
    }
    stub(documentTabInteractor) { mock in
      when(mock.onFilterChangeState()).then { AsyncStream { _ in } }
    }
    stub(transactionTabInteractor) { mock in
      when(mock.onFilterChangeState()).then { AsyncStream { _ in } }
    }
    stub(deepLinkController) { mock in
      when(mock.setDocumentsLoaded()).thenDoNothing()
      when(mock.getPendingDeepLinkAction()).thenReturn(nil)
    }
  }

  override func tearDown() {
    interactor = nil
    homeTabInteractor = nil
    documentTabInteractor = nil
    transactionTabInteractor = nil
    deepLinkController = nil
    super.tearDown()
  }

  @MainActor
  func testDeinit_WhenTheDashboardIsReplaced_ThenItDoesNotStayInMemory() async {
    // Given
    var viewModel: DashboardViewModel<MockRouterHost>? = makeViewModel()
    weak let released = viewModel
    await viewModel?.onCreate()
    XCTAssertNotNil(viewModel?.viewState.documentTab)

    // When
    viewModel = nil

    // Then
    XCTAssertNil(viewModel)
    XCTAssertNil(released)
  }
}

private extension TestDashboardViewModel {

  @MainActor
  func makeViewModel() -> DashboardViewModel<MockRouterHost> {
    DashboardViewModel(
      router: MockRouterHost(),
      dashboardInteractor: interactor,
      homeTabInteractor: homeTabInteractor,
      documentTabInteractor: documentTabInteractor,
      transactionTabInteractor: transactionTabInteractor,
      deepLinkController: deepLinkController
    )
  }
}
