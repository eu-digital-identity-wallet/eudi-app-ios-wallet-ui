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

  /// The link opens against loaded documents only.
  @MainActor
  func testOnCreate_WhenALinkWaits_ThenTheDocumentsAndTheWorkersComeBeforeIt() async {
    // Given
    let viewModel = makeViewModel()
    let calls = RecordingCallLog()
    stubPendingLink(in: calls)
    stub(interactor) { mock in
      when(mock.loadDocuments()).then { calls.record("loadDocuments") }
      when(mock.startWorkers()).then { calls.record("startWorkers") }
    }
    stub(deepLinkController) { mock in
      when(mock.setDocumentsLoaded()).then { calls.record("setDocumentsLoaded") }
    }

    // When
    await viewModel.onCreate()

    // Then
    XCTAssertEqual(calls.entries, ["loadDocuments", "setDocumentsLoaded", "startWorkers", "handleDeepLinkAction"])
  }

  @MainActor
  func testOnCreate_WhenTheDocumentsAreStillLoading_ThenThereAreNoTabs() async {
    // Given
    let loading = HeldCall()
    let heldInteractor = StubDashboardInteractor(loadDocuments: loading)
    let viewModel = makeViewModel(interactor: heldInteractor)

    // When
    let creation = Task { await viewModel.onCreate() }
    await loading.waitUntilReached()

    // Then
    XCTAssertNil(viewModel.viewState.homeTab)
    verify(deepLinkController, never()).setDocumentsLoaded()

    // When
    await loading.end()
    await creation.value

    // Then
    XCTAssertNotNil(viewModel.viewState.homeTab)
    verify(deepLinkController).setDocumentsLoaded()
  }

  /// A check that a worker starts must find the tabs, which show its result.
  @MainActor
  func testOnCreate_WhenTheWorkersStart_ThenTheTabsAreThere() async {
    // Given
    let start = HeldCall()
    let heldInteractor = StubDashboardInteractor(startWorkers: start)
    let viewModel = makeViewModel(interactor: heldInteractor)

    // When
    let creation = Task { await viewModel.onCreate() }
    await start.waitUntilReached()

    // Then
    XCTAssertNotNil(viewModel.viewState.homeTab)
    XCTAssertNotNil(viewModel.viewState.documentTab)
    XCTAssertNotNil(viewModel.viewState.historyTab)
    await start.end()
    await creation.value
  }

  @MainActor
  func testOnCreate_WhenTheDashboardComesBack_ThenOnlyAWaitingLinkIsHandled() async {
    // Given
    let viewModel = makeViewModel()
    await viewModel.onCreate()
    let calls = RecordingCallLog()
    stubPendingLink(in: calls)

    // When
    await viewModel.onCreate()

    // Then
    XCTAssertEqual(calls.entries, ["handleDeepLinkAction"])
    verify(interactor, times(1)).loadDocuments()
    verify(interactor, times(1)).startWorkers()
    verify(deepLinkController, times(1)).setDocumentsLoaded()
  }

  @MainActor
  func testOnCreate_WhenNoLinkWaits_ThenNoneIsHandled() async {
    // Given
    let viewModel = makeViewModel()

    // When
    await viewModel.onCreate()

    // Then
    XCTAssertNotNil(viewModel.viewState.homeTab)
    XCTAssertNotNil(viewModel.viewState.historyTab)
    verify(deepLinkController, never()).handleDeepLinkAction(routerHost: any(), deepLinkExecutable: any())
  }

  /// The registration pass can take as long as it likes: it holds up neither the workers nor the link.
  @MainActor
  func testOnCreate_WhenTheRegistrationPassHangs_ThenTheLinkIsStillHandled() async {
    // Given
    let pass = HeldCall()
    let viewModel = makeViewModel(interactor: StubDashboardInteractor(reconcileRegistrations: pass))
    let calls = RecordingCallLog()
    stubPendingLink(in: calls)

    // When
    let creation = Task { await viewModel.onCreate() }
    await waitUntil { !calls.entries.isEmpty }

    // Then
    XCTAssertEqual(calls.entries, ["handleDeepLinkAction"])
    await pass.end()
    await creation.value
  }
}

private extension TestDashboardViewModel {

  func stubPendingLink(in calls: RecordingCallLog) {
    let url = URL(string: "openid-credential-offer://?credential_offer_uri=https%3A%2F%2Fissuer.example.com")!
    let deepLink = DeepLink.Executable(
      link: URLComponents(url: url, resolvingAgainstBaseURL: true)!,
      plainUrl: url,
      action: .credential_offer
    )
    stub(deepLinkController) { mock in
      when(mock.getPendingDeepLinkAction()).thenReturn(deepLink)
      when(mock.handleDeepLinkAction(routerHost: any(), deepLinkExecutable: any())).then { _, _ in
        calls.record("handleDeepLinkAction")
      }
    }
  }

  @MainActor
  func waitUntil(seconds: TimeInterval = 1, _ condition: () -> Bool) async {
    for _ in 0..<Int(seconds / 0.02) where !condition() {
      try? await Task.sleep(seconds: 0.02)
    }
  }

  @MainActor
  func makeViewModel(interactor: DashboardInteractor? = nil) -> DashboardViewModel<MockRouterHost> {
    DashboardViewModel(
      router: MockRouterHost(),
      dashboardInteractor: interactor ?? self.interactor,
      homeTabInteractor: homeTabInteractor,
      documentTabInteractor: documentTabInteractor,
      transactionTabInteractor: transactionTabInteractor,
      deepLinkController: deepLinkController
    )
  }
}

/// Holds the calls that a test gives; the others return at once.
private actor StubDashboardInteractor: DashboardInteractor {

  private let heldLoad: HeldCall?
  private let heldPass: HeldCall?
  private let heldStart: HeldCall?

  init(
    loadDocuments heldLoad: HeldCall? = nil,
    reconcileRegistrations heldPass: HeldCall? = nil,
    startWorkers heldStart: HeldCall? = nil
  ) {
    self.heldLoad = heldLoad
    self.heldPass = heldPass
    self.heldStart = heldStart
  }

  func loadDocuments() async {
    await heldLoad?.hold()
  }

  func reconcileRegistrations() async {
    await heldPass?.hold()
  }

  func startWorkers() async {
    await heldStart?.hold()
  }
}
