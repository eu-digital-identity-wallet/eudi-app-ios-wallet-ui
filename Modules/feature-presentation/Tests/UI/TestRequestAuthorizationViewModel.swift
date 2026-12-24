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
import logic_business
@testable import logic_core
@testable import feature_common
@testable import feature_presentation
@testable import logic_test
@testable import feature_test

/// The order of the document provider extension's sheet: the first authentication shows the request, and only one asked
/// for by Accept sends anything.
final class TestRequestAuthorizationViewModel: EudiTest {

  private let request = MockDocumentProviderRequest()
  private let interactor = MockRequestAuthorizationInteractor()

  @MainActor
  func testInitialize_WhenTheSheetOpens_ThenAsksForAuthenticationBeforeAnythingIsLoaded() async {
    // Given
    let viewModel = makeViewModel()

    // When
    viewModel.initialize()
    await waitUntil(seconds: 0.2) { !viewModel.viewState.options.isEmpty }

    // Then
    XCTAssertTrue(viewModel.showBiometryView)
    XCTAssertTrue(viewModel.viewState.options.isEmpty)
    XCTAssertTrue(viewModel.createBiometryConfig().isPreAuthorization)
    verify(interactor, never()).loadRequestData(request: any())
  }

  @MainActor
  func testHandleBiometryAuthenticated_WhenItIsTheFirst_ThenShowsTheRequestAndSendsNothing() async {
    // Given
    let viewModel = makeViewModel()
    viewModel.initialize()

    // When
    viewModel.handleBiometryAuthenticated()
    await waitUntil { !viewModel.viewState.isLoading }

    // Then
    XCTAssertFalse(viewModel.showBiometryView)
    XCTAssertEqual(viewModel.viewState.options.map { $0.map(\.id) }, [["portrait"], ["plain"]])
    XCTAssertEqual(viewModel.viewState.options.map { $0.map(\.section.title) }, [["Title of portrait"], ["Title of plain"]])
    XCTAssertEqual(viewModel.viewState.warning, .accessCertificateNotTrusted)
    XCTAssertFalse(viewModel.createBiometryConfig().isPreAuthorization)
    verify(interactor, never()).acceptVerification(request: any(), selection: any())
  }

  @MainActor
  func testHandleBiometryAuthenticated_WhenTheSameScreenSignalsTwice_ThenTheSecondDoesNotSend() async {
    // Given
    let viewModel = makeViewModel()
    viewModel.initialize()
    viewModel.isRiskAcknowledged = true
    viewModel.handleBiometryAuthenticated()
    await waitUntil { !viewModel.viewState.isLoading }

    // When
    viewModel.handleBiometryAuthenticated()
    await waitUntil(seconds: 0.2) { viewModel.viewState.isLoading }

    // Then
    XCTAssertFalse(viewModel.viewState.isLoading)
    verify(interactor, times(1)).loadRequestData(request: any())
    verify(interactor, never()).acceptVerification(request: any(), selection: any())
  }

  @MainActor
  func testInitialize_WhenTheUserHasAuthenticated_ThenDoesNotAskAgain() async {
    // Given
    let viewModel = await makeLoadedViewModel()

    // When
    viewModel.initialize()

    // Then
    XCTAssertFalse(viewModel.showBiometryView)
  }

  @MainActor
  func testHandleBiometryAuthenticated_WhenItFollowsAccept_ThenSendsTheSelectedOption() async {
    // Given
    let viewModel = await makeLoadedViewModel()
    viewModel.isRiskAcknowledged = true
    viewModel.onOptionSelected(index: 1)
    let sent = expectSending(of: "plain")

    // When
    viewModel.onAcceptClick()
    let asksForAuthentication = viewModel.showBiometryView
    viewModel.handleBiometryAuthenticated()

    // Then
    XCTAssertTrue(asksForAuthentication)
    await fulfillment(of: [sent], timeout: 3)
    verify(interactor, times(1)).loadRequestData(request: any())
  }

  @MainActor
  func testAcceptVerification_WhenTheWarningIsNotAcknowledged_ThenSendsNothing() async {
    // Given
    let viewModel = await makeLoadedViewModel()

    // When
    await viewModel.acceptVerification()

    // Then
    XCTAssertFalse(viewModel.canAccept)
    verify(interactor, never()).acceptVerification(request: any(), selection: any())
  }

  @MainActor
  func testAcceptVerification_WhenTheWebsiteIsVerified_ThenNeedsNoAcknowledgement() async {
    // Given
    let viewModel = await makeLoadedViewModel(isRelyingPartyVerified: true)
    let sent = expectSending(of: "portrait")

    // When
    await viewModel.acceptVerification()

    // Then
    XCTAssertNil(viewModel.viewState.warning)
    await fulfillment(of: [sent], timeout: 3)
  }

  @MainActor
  func testAcceptVerification_WhenTheResponseFails_ThenShowsWhy() async {
    // Given
    let viewModel = await makeLoadedViewModel()
    viewModel.isRiskAcknowledged = true
    stub(interactor) { mock in
      when(mock.acceptVerification(request: any(), selection: any())).thenThrow(WalletCoreError.documentBlocked)
    }

    // When
    await viewModel.acceptVerification()

    // Then
    XCTAssertEqual(viewModel.viewState.errorMessage, WalletCoreError.documentBlocked.localizedDescription)
    XCTAssertFalse(viewModel.viewState.isLoading)
  }

  @MainActor
  func testLoadRequest_WhenTheRequestIsDeclined_ThenShowsWhyAndOffersNothing() async {
    // Given
    let viewModel = makeViewModel()
    stub(interactor) { mock in
      when(mock.loadRequestData(request: any())).thenThrow(WalletCoreError.documentOfferingDisabled)
    }

    // When
    await viewModel.loadRequest()

    // Then
    XCTAssertEqual(viewModel.viewState.errorMessage, WalletCoreError.documentOfferingDisabled.localizedDescription)
    XCTAssertFalse(viewModel.viewState.isLoading)
    XCTAssertTrue(viewModel.viewState.options.isEmpty)
  }

  @MainActor
  func testOnOptionSelected_WhenAnotherOptionIsChosen_ThenThePortraitNoticeFollowsIt() async {
    // Given
    let viewModel = await makeLoadedViewModel()
    let first = viewModel.viewState.requestsUserImage

    // When
    viewModel.onOptionSelected(index: 1)
    let second = viewModel.viewState.requestsUserImage
    viewModel.onOptionSelected(index: 2)

    // Then
    XCTAssertTrue(first)
    XCTAssertFalse(second)
    XCTAssertEqual(viewModel.viewState.selectedOptionIndex, 1)
  }

  @MainActor
  func testOnAcceptClick_WhenAPortraitWouldBeSent_ThenAsksForAConfirmationFirst() async {
    // Given
    let viewModel = await makeLoadedViewModel()

    // When
    viewModel.onAcceptClick()
    let isConfirming = viewModel.isUserImageConfirmationShowing
    let asksBeforeTheConfirmation = viewModel.showBiometryView
    viewModel.onUserImageShareConfirmed()

    // Then
    XCTAssertTrue(isConfirming)
    XCTAssertFalse(asksBeforeTheConfirmation)
    XCTAssertFalse(viewModel.isUserImageConfirmationShowing)
    XCTAssertTrue(viewModel.showBiometryView)
  }

  @MainActor
  func testCancelRequest_WhenTheUserRejects_ThenTheRequestIsCancelled() async {
    // Given
    let viewModel = await makeLoadedViewModel()
    let cancelled = expectation(description: "the request is cancelled")
    stub(interactor) { mock in
      when(mock.cancelRequest(request: any())).then { _ in cancelled.fulfill() }
    }

    // When
    viewModel.cancelRequest()

    // Then
    await fulfillment(of: [cancelled], timeout: 3)
    verify(interactor, never()).acceptVerification(request: any(), selection: any())
  }
}

private extension TestRequestAuthorizationViewModel {

  /// The sheet for a request with two options: the document `portrait`, with a picture of the holder, and `plain`.
  @MainActor
  func makeViewModel(isRelyingPartyVerified: Bool = false) -> RequestAuthorizationViewModel {
    stub(interactor) { mock in
      when(mock.loadRequestData(request: any())).thenReturn(
        AuthorizationUIModel(
          issuerName: "https://verifier.example",
          options: [option(id: "portrait", requestsUserImage: true), option(id: "plain", requestsUserImage: false)],
          isRelyingPartyVerified: isRelyingPartyVerified,
          authorityKeyIdentifier: []
        )
      )
      when(mock.acceptVerification(request: any(), selection: any())).thenDoNothing()
    }
    return RequestAuthorizationViewModel(request: request, interactor: interactor)
  }

  /// The sheet after the first authentication, with the request shown.
  @MainActor
  func makeLoadedViewModel(isRelyingPartyVerified: Bool = false) async -> RequestAuthorizationViewModel {
    let viewModel = makeViewModel(isRelyingPartyVerified: isRelyingPartyVerified)
    viewModel.initialize()
    viewModel.handleBiometryAuthenticated()
    await waitUntil { !viewModel.viewState.isLoading }
    return viewModel
  }

  func option(id: String, requestsUserImage: Bool) -> AuthorizationUIOption {
    AuthorizationUIOption(
      documents: [AuthorizationUIDocument(id: id, name: "Title of \(id)")],
      selection: selection(id: id),
      requestsUserImage: requestsUserImage
    )
  }

  func selection(id: String) -> DocumentProviderSelection {
    DocumentProviderSelection(documents: [Constants.requestedPid(id: id)])
  }

  /// Expects one response, with the document `id` only.
  func expectSending(of id: String) -> XCTestExpectation {
    let sent = expectation(description: "the selected option is sent")
    let expected = selection(id: id)
    stub(interactor) { mock in
      when(mock.acceptVerification(request: any(), selection: equal(to: expected))).then { _ in sent.fulfill() }
    }
    return sent
  }

  @MainActor
  func waitUntil(seconds: TimeInterval = 5, _ condition: () -> Bool) async {
    for _ in 0..<Int(seconds / 0.02) where !condition() {
      try? await Task.sleep(seconds: 0.02)
    }
  }
}
