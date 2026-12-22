/*
 * Copyright (c) 2026 European Commission
 *
 * Licensed under the EUPL, Version 1.2 or - as soon they will be approved by the European
 * Commission - subsequent versions of the EUPL (the "Licence"); You may not use this work
 * except in compliance with the Licence.
 * You may obtain a copy of the Licence at:
 * https://joinup.ec.europa.eu/software/page/eupl
 *
 * Unless required by applicable law or agreed to in writing, software distributed under
 * the Licence is distributed on an "AS IS" basis, WITHOUT WARRANTIES OR CONDITIONS OF
 * ANY KIND, either express or implied. See the Licence for the specific language
 * governing permissions and limitations under the Licence.
 */
import XCTest
@testable import feature_common
@testable import feature_issuance
@testable import logic_core
@testable import logic_test
@testable import logic_ui

final class TestIssuanceCancellation: EudiTest {

  @MainActor
  func testOfferDisappearance_WhenIssuing_ThenCancelsAndIgnoresSuccess() async {
    // Given
    let issuance = RecordingIssuance()
    let unexpectedNavigation = expectation(description: "The superseded offer navigated")
    unexpectedNavigation.isInverted = true
    let router = MockRouterHost()
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in unexpectedNavigation.fulfill() }
    }
    let viewModel = DocumentOfferViewModel(
      router: router,
      interactor: StubDocumentOfferInteractor(issuance: issuance),
      config: UIConfig.Generic(
        arguments: ["uri": "offer"],
        navigationSuccessType: .push(.featureDashboardModule(.dashboard)),
        navigationCancelType: .pop
      )
    )

    // When
    viewModel.onIssueDocuments()
    await fulfillment(of: [issuance.started], timeout: 5)
    viewModel.onDisappear()
    issuance.finish()

    // Then
    await fulfillment(of: [issuance.cancelled], timeout: 2)
    await fulfillment(of: [unexpectedNavigation], timeout: 0.5)
    XCTAssertFalse(viewModel.viewState.isLoading)
    XCTAssertNil(viewModel.viewState.error)
  }

  @MainActor
  func testAddDocumentDisappearance_WhenIssuing_ThenCancelsAndIgnoresSuccess() async {
    // Given
    let issuance = RecordingIssuance()
    let unexpectedFetch = expectation(description: "The superseded issuance fetched a document")
    unexpectedFetch.isInverted = true
    let viewModel = AddDocumentViewModel(
      router: PreviewRouter(),
      interactor: StubAddDocumentInteractor(issuance: issuance, fetchCalled: unexpectedFetch),
      deepLinkController: MockDeepLinkController(),
      config: IssuanceFlowUiConfig(flow: .noDocument)
    )

    // When
    viewModel.onClick(issuerId: "issuer", configIds: ["pid"], docTypeIdentifier: .mDocPid)
    await fulfillment(of: [issuance.started], timeout: 5)
    viewModel.onDisappear()
    issuance.finish()

    // Then
    await fulfillment(of: [issuance.cancelled], timeout: 2)
    await fulfillment(of: [unexpectedFetch], timeout: 0.5)
    XCTAssertFalse(viewModel.viewState.isLoading)
    XCTAssertNil(viewModel.viewState.error)
  }

  @MainActor
  func testOfferDisappearance_WhenDynamicIssuanceReturnsLate_ThenClearsAndStopsSession() async {
    // Given
    let issuance = RecordingIssuance()
    let presentation = RecordingDynamicIssuanceSession()
    let viewModel = DocumentOfferViewModel(
      router: PreviewRouter(),
      interactor: StubDocumentOfferInteractor(issuance: issuance, issueResult: .dynamicIssuance(presentation.session)),
      config: UIConfig.Generic(
        arguments: ["uri": "offer"],
        navigationSuccessType: .push(.featureDashboardModule(.dashboard)),
        navigationCancelType: .pop
      )
    )

    // When
    viewModel.onIssueDocuments()
    await fulfillment(of: [issuance.started], timeout: 5)
    viewModel.onDisappear()
    issuance.finish()

    // Then
    await fulfillment(of: [presentation.stopped], timeout: 2)
    presentation.assertClearedAndStopped()
  }

  @MainActor
  func testAddDocumentDisappearance_WhenDynamicIssuanceReturnsLate_ThenClearsAndStopsSession() async {
    // Given
    let issuance = RecordingIssuance()
    let presentation = RecordingDynamicIssuanceSession()
    let viewModel = AddDocumentViewModel(
      router: PreviewRouter(),
      interactor: StubAddDocumentInteractor(issuance: issuance, issueResult: .dynamicIssuance(presentation.session)),
      deepLinkController: MockDeepLinkController(),
      config: IssuanceFlowUiConfig(flow: .noDocument)
    )

    // When
    viewModel.onClick(issuerId: "issuer", configIds: ["pid"], docTypeIdentifier: .mDocPid)
    await fulfillment(of: [issuance.started], timeout: 5)
    viewModel.onDisappear()
    issuance.finish()

    // Then
    await fulfillment(of: [presentation.stopped], timeout: 2)
    presentation.assertClearedAndStopped()
  }

  @MainActor
  func testAddDocumentDisappearance_WhenFetchingIssuedDocument_ThenIgnoresFetchResult() async {
    // Given
    let issuance = RecordingIssuance()
    issuance.finish()
    let fetch = RecordingIssuance()
    let unexpectedNavigation = expectation(description: "The superseded document fetch navigated")
    unexpectedNavigation.isInverted = true
    let router = MockRouterHost()
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in unexpectedNavigation.fulfill() }
    }
    let viewModel = AddDocumentViewModel(
      router: router,
      interactor: StubAddDocumentInteractor(issuance: issuance, fetchIssuance: fetch, fetchResult: .success([])),
      deepLinkController: MockDeepLinkController(),
      config: IssuanceFlowUiConfig(flow: .noDocument)
    )

    // When
    viewModel.onClick(issuerId: "issuer", configIds: ["pid"], docTypeIdentifier: .mDocPid)
    await fulfillment(of: [fetch.started], timeout: 5)
    viewModel.onDisappear()
    fetch.finish()

    // Then
    await fulfillment(of: [fetch.cancelled], timeout: 2)
    await fulfillment(of: [unexpectedNavigation], timeout: 0.5)
    XCTAssertFalse(viewModel.viewState.isLoading)
    XCTAssertNil(viewModel.viewState.error)
  }

  @MainActor
  func testOfferCodeDisappearance_WhenIssuing_ThenCancelsAndIgnoresSuccess() async {
    // Given
    let issuance = RecordingIssuance()
    let unexpectedNavigation = expectation(description: "The issuance that was left navigated")
    unexpectedNavigation.isInverted = true
    let router = MockRouterHost()
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in unexpectedNavigation.fulfill() }
    }
    let viewModel = OfferCodeViewModel(
      router: router,
      interactor: StubDocumentOfferInteractor(issuance: issuance),
      config: makeCodeConfig()
    )

    // When
    viewModel.codeInput = "1234"
    await fulfillment(of: [issuance.started], timeout: 5)
    viewModel.onDisappear()
    issuance.finish()

    // Then
    await fulfillment(of: [issuance.cancelled], timeout: 2)
    await fulfillment(of: [unexpectedNavigation], timeout: 0.5)
    XCTAssertFalse(viewModel.viewState.isLoading)
    XCTAssertNil(viewModel.viewState.error)
  }

  @MainActor
  func testOfferCodeDisappearance_WhenDynamicIssuanceReturnsLate_ThenClearsAndStopsSession() async {
    // Given
    let issuance = RecordingIssuance()
    let presentation = RecordingDynamicIssuanceSession()
    let viewModel = OfferCodeViewModel(
      router: PreviewRouter(),
      interactor: StubDocumentOfferInteractor(issuance: issuance, issueResult: .dynamicIssuance(presentation.session)),
      config: makeCodeConfig()
    )

    // When
    viewModel.codeInput = "1234"
    await fulfillment(of: [issuance.started], timeout: 5)
    viewModel.onDisappear()
    issuance.finish()

    // Then
    await fulfillment(of: [presentation.stopped], timeout: 2)
    presentation.assertClearedAndStopped()
  }

  @MainActor
  func testOfferCode_WhenAnotherCodeIsEnteredWhileIssuing_ThenIssuesOnce() async {
    // Given
    let issuance = RecordingIssuance()
    let secondIssuance = expectation(description: "A second issuance started")
    secondIssuance.expectedFulfillmentCount = 2
    secondIssuance.isInverted = true
    let viewModel = OfferCodeViewModel(
      router: PreviewRouter(),
      interactor: StubDocumentOfferInteractor(issuance: issuance, issueCalled: secondIssuance),
      config: makeCodeConfig()
    )

    // When
    viewModel.codeInput = "1234"
    await fulfillment(of: [issuance.started], timeout: 5)
    viewModel.codeInput = "5678"

    // Then
    await fulfillment(of: [secondIssuance], timeout: 1)
    XCTAssertTrue(viewModel.viewState.isLoading)
  }
}

private extension TestIssuanceCancellation {
  func makeCodeConfig() -> IssuanceCodeUiConfig {
    IssuanceCodeUiConfig(
      offerUri: "offer",
      issuerName: "Issuer",
      txCodeLength: 4,
      docOffers: [],
      successNavigation: .push(.featureDashboardModule(.dashboard)),
      navigationCancelType: .pop
    )
  }
}

private struct RecordingIssuance: Sendable {
  let started = XCTestExpectation(description: "Issuance started")
  let cancelled = XCTestExpectation(description: "Issuance observed cancellation")
  private let gate = AsyncStream.makeStream(of: Void.self)

  func run() async {
    var pending = gate.stream.makeAsyncIterator()
    started.fulfill()
    _ = await pending.next()
    if Task.isCancelled {
      cancelled.fulfill()
    }
  }

  func finish() {
    gate.continuation.finish()
  }
}

private struct StubDocumentOfferInteractor: DocumentOfferInteractor {
  let issuance: RecordingIssuance
  var issueResult: OfferResultPartialState = .success(.featureDashboardModule(.dashboard))
  var issueCalled: XCTestExpectation?

  func processOfferRequest(with uri: String) async -> OfferRequestPartialState {
    .failure(WalletCoreError.unableToIssueAndStore)
  }

  func issueDocuments(
    with uri: String,
    issuerName: String,
    docOffers: [OfferedDocModel],
    successNavigation: UIConfig.TwoWayNavigationType,
    txCodeValue: String?
  ) async -> OfferResultPartialState {
    issueCalled?.fulfill()
    await issuance.run()
    return issueResult
  }

  func resumeDynamicIssuance(
    issuerName: String,
    successNavigation: UIConfig.TwoWayNavigationType
  ) async -> OfferDynamicIssuancePartialState {
    .noPending
  }

  func fetchStoredDocuments(documentIds: [String]) async -> OfferDocumentsPartialState {
    .failure(WalletCoreError.unableFetchDocument)
  }
}

private struct StubAddDocumentInteractor: AddDocumentInteractor {
  let issuance: RecordingIssuance
  var issueResult: IssueResultPartialState = .success(["issued"], notIssuedDocumentNames: [])
  var fetchCalled: XCTestExpectation?
  var fetchIssuance: RecordingIssuance?
  var fetchResult: IssueDocumentsPartialState = .failure(WalletCoreError.unableFetchDocument)

  func fetchScopedDocuments(with flow: IssuanceFlowUiConfig.Flow) async -> ScopedDocumentsPartialState {
    .success([:])
  }

  func issueDocument(
    issuerId: String,
    configIds: [String],
    docTypeIdentifier: DocumentTypeIdentifier
  ) async -> IssueResultPartialState {
    await issuance.run()
    return issueResult
  }

  func resumeDynamicIssuance() async -> IssueDynamicDocumentPartialState {
    .noPending
  }

  func fetchStoredDocuments(documentIds: [String]) async -> IssueDocumentsPartialState {
    fetchCalled?.fulfill()
    await fetchIssuance?.run()
    return fetchResult
  }
}
