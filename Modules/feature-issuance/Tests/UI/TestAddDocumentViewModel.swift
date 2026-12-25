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
@testable import feature_common
@testable import feature_issuance
@testable import logic_core
@testable import logic_resources
@testable import logic_test
@testable import logic_ui

final class TestAddDocumentViewModel: EudiTest {

  @MainActor
  func testIssue_WhenDeferredWithDocumentAndIssuerNames_ThenTheTextNamesBoth() async {
    // Given
    let fixture = makeFixture(issueResult: .deferredSuccess(makeScopedDocument(name: "PID", issuer: "Issuer")))

    // When
    issue(with: fixture)
    await fulfillment(of: [fixture.didNavigate], timeout: 5)

    // Then
    XCTAssertEqual(
      successConfig(pushedOn: fixture.router)?.subtitle,
      .scopedIssuanceSuccessDeferredCaptionDocNameAndIssuer(["PID", "Issuer"])
    )
  }

  @MainActor
  func testIssue_WhenDeferredWithoutAnIssuerName_ThenTheTextNamesTheDocument() async {
    // Given
    let fixture = makeFixture(issueResult: .deferredSuccess(makeScopedDocument(name: "PID", issuer: "")))

    // When
    issue(with: fixture)
    await fulfillment(of: [fixture.didNavigate], timeout: 5)

    // Then
    XCTAssertEqual(
      successConfig(pushedOn: fixture.router)?.subtitle,
      .scopedIssuanceSuccessDeferredCaptionDocName(["PID"])
    )
  }

  /// The result of an issuance that is resumed after a presentation carries no names.
  @MainActor
  func testInitialize_WhenAResumedIssuanceIsDeferred_ThenTheTextNamesNothing() async {
    // Given
    let fixture = makeFixture(resumeResult: .deferredSuccess)

    // When
    await fixture.viewModel.initialize()

    // Then
    XCTAssertEqual(
      successConfig(pushedOn: fixture.router)?.subtitle,
      .scopedIssuanceSuccessDeferredCaption
    )
  }

  @MainActor
  func testIssue_WhenTheIssuerIsNotTrusted_ThenOnlyTheTrustAlertIsShown() async {
    // Given
    let fixture = makeFixture(issueResult: .issuerNotTrusted)

    // When
    issue(with: fixture)
    await waitUntil { !fixture.viewModel.viewState.isLoading }

    // Then
    XCTAssertTrue(fixture.viewModel.isTrustBlockedAlertShowing)
    XCTAssertFalse(fixture.viewModel.isRegistrationBlockedAlertShowing)
    XCTAssertNil(fixture.viewModel.viewState.error)
    XCTAssertFalse(fixture.viewModel.viewState.isLoading)
    verify(fixture.router, never()).push(with: any())
  }

  @MainActor
  func testIssue_WhenTheUserCancels_ThenTheListIsShownAgainWithoutAnError() async {
    // Given
    let fixture = makeFixture(issueResult: .cancelled)

    // When
    issue(with: fixture)
    await waitUntil { !fixture.viewModel.viewState.isLoading }

    // Then
    XCTAssertNil(fixture.viewModel.viewState.error)
    XCTAssertFalse(fixture.viewModel.viewState.isLoading)
    verify(fixture.router, never()).push(with: any())
  }

  @MainActor
  func testIssue_WhenItFails_ThenTheErrorIsShown() async {
    // Given
    let fixture = makeFixture(issueResult: .failure(WalletCoreError.unableToIssueAndStore))

    // When
    issue(with: fixture)
    await waitUntil { !fixture.viewModel.viewState.isLoading }

    // Then
    XCTAssertEqual(
      fixture.viewModel.viewState.error?.description,
      .custom(WalletCoreError.unableToIssueAndStore.errorMessage)
    )
    XCTAssertFalse(fixture.viewModel.viewState.isLoading)
    verify(fixture.router, never()).push(with: any())
  }

  /// A link that opens a wallet without documents is kept until the PIN is created; this screen then opens it.
  @MainActor
  func testInitialize_WhenAnOfferLinkIsKept_ThenTheOfferOpensOnce() async {
    // Given
    let fixture = makeFixture(keptLink: makeDeepLink("openid-credential-offer://offer", action: .credential_offer))

    // When
    await fixture.viewModel.initialize()

    // Then
    let captor = ArgumentCaptor<AppRoute>()
    verify(fixture.router).push(with: captor.capture())
    guard case .featureIssuanceModule(.credentialOfferRequest(let config)) = captor.value else {
      return XCTFail("The offer did not open")
    }
    XCTAssertEqual((config as? UIConfig.Generic)?.arguments, ["uri": "openid-credential-offer://offer"])
    verify(fixture.deepLinkController).removeCachedDeepLinkURL()
  }

  /// Without a document there is nothing to present, so the link stays for the home screen.
  @MainActor
  func testInitialize_WhenAPresentationLinkIsKept_ThenItStaysKept() async {
    // Given
    let fixture = makeFixture(keptLink: makeDeepLink("eudi-openid4vp://request", action: .openid4vp))

    // When
    await fixture.viewModel.initialize()

    // Then
    verify(fixture.router, never()).push(with: any())
    verify(fixture.deepLinkController, never()).removeCachedDeepLinkURL()
  }
}

private extension TestAddDocumentViewModel {

  struct Fixture {
    let viewModel: AddDocumentViewModel<MockRouterHost>
    let router: MockRouterHost
    let deepLinkController: MockDeepLinkController
    let didNavigate: XCTestExpectation
  }

  func makeScopedDocument(name: String, issuer: String) -> ScopedDocument {
    ScopedDocument(
      name: name,
      issuer: issuer,
      order: 0,
      configId: "pid",
      isPid: true,
      docTypeIdentifier: .mDocPid
    )
  }

  func makeDeepLink(_ link: String, action: DeepLink.Action) -> DeepLink.Executable {
    let url = URL(string: link)!
    return DeepLink.Executable(
      link: URLComponents(url: url, resolvingAgainstBaseURL: true)!,
      plainUrl: url,
      action: action
    )
  }

  /// The configuration of the success screen pushed on `router`, if one was.
  func successConfig(pushedOn router: MockRouterHost) -> UIConfig.Success? {
    let captor = ArgumentCaptor<AppRoute>()
    verify(router).push(with: captor.capture())
    guard case .featureCommonModule(.genericSuccess(let config)) = captor.value else { return nil }
    return config as? UIConfig.Success
  }

  @MainActor
  func issue(with fixture: Fixture) {
    fixture.viewModel.onClick(issuerId: "issuer", configIds: ["pid"], docTypeIdentifier: .mDocPid)
  }

  @MainActor
  func waitUntil(seconds: TimeInterval = 1, _ condition: () -> Bool) async {
    for _ in 0..<Int(seconds / 0.02) where !condition() {
      try? await Task.sleep(seconds: 0.02)
    }
  }

  @MainActor
  func makeFixture(
    issueResult: IssueResultPartialState = .cancelled,
    resumeResult: IssueDynamicDocumentPartialState = .noPending,
    keptLink: DeepLink.Executable? = nil
  ) -> Fixture {
    let didNavigate = XCTestExpectation(description: "The view model navigated")
    didNavigate.assertForOverFulfill = true
    let router = MockRouterHost()
    let interactor = MockAddDocumentInteractor()
    let deepLinkController = MockDeepLinkController()
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in didNavigate.fulfill() }
    }
    stub(interactor) { mock in
      when(mock.fetchScopedDocuments(with: any())).thenReturn(.success([:]))
      when(mock.issueDocument(issuerId: any(), configIds: any(), docTypeIdentifier: any())).thenReturn(issueResult)
      when(mock.resumeDynamicIssuance()).thenReturn(resumeResult)
    }
    stub(deepLinkController) { mock in
      when(mock.getPendingDeepLinkAction()).thenReturn(keptLink)
      when(mock.removeCachedDeepLinkURL()).thenDoNothing()
    }
    return Fixture(
      viewModel: AddDocumentViewModel(
        router: router,
        interactor: interactor,
        deepLinkController: deepLinkController,
        config: IssuanceFlowUiConfig(flow: .noDocument)
      ),
      router: router,
      deepLinkController: deepLinkController,
      didNavigate: didNavigate
    )
  }
}
