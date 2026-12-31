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
import os
import logic_business
@testable import logic_ui
@testable import logic_test
@testable import logic_core

final class TestDeepLinkController: EudiTest {
  
  var controller: DeepLinkController!
  var prefsController: MockPrefsController!
  var urlSchemaController: MockUrlSchemaController!
  var routerHost: MockRouterHost!
  var walletKitController: MockWalletKitController!

  override func setUp() {
    self.prefsController = MockPrefsController()
    self.urlSchemaController = MockUrlSchemaController()
    self.routerHost = MockRouterHost()
    self.walletKitController = MockWalletKitController()
    stub(prefsController) { mock in
      when(mock.remove(forKey: any())).thenDoNothing()
    }
    stub(urlSchemaController) { mock in
      when(mock.retrieveSchemas(with: any())).then { type in Self.mockedSchemas[type] ?? [] }
    }
    stub(walletKitController) { mock in
      when(mock.stopPresentation()).thenDoNothing()
    }
    self.controller = DeepLinkControllerImpl(
      prefsController: prefsController,
      urlSchemaController: urlSchemaController,
      walletKitController: walletKitController,
      rqesCallbackUris: ["rqes://oauth/callback"],
      isCovered: { false }
    )
    controller.setDocumentsLoaded()
  }
  
  override func tearDown() {
    self.controller = nil
    self.prefsController = nil
    self.urlSchemaController = nil
    self.routerHost = nil
    self.walletKitController = nil
  }
  
  func testHasDeepLink_WhenUrlIsAValidOpenId4VPDeepLink_ThenReturnDeepLinkActionWithOpenId4VPType() {
    // Given
    let expected = Self.mockedOpenId4VPDeepLinkAction
    stub(urlSchemaController) { mock in
      when(mock.retrieveSchemas(with: any())).thenReturn(["eudi-openid4vp", "mdoc-openid4vp"])
    }

    // When
    let action = controller.hasDeepLink(url: Self.mockedOpenId4VPUrl)

    // Then
    XCTAssertEqual(action, expected)
  }
  
  func testHasDeepLink_WhenTheLinkUsesARegisteredScheme_ThenEachStartsItsFlow() throws {
    // Given
    let controller = makeController(urlSchemaController: UrlSchemaControllerImpl(infoDictionary: try walletPlist()))
    let expected: [(String, DeepLink.Action)] = [
      ("eudi-openid4vp://?client_id=verifier", .openid4vp),
      ("mdoc-openid4vp://?client_id=verifier", .openid4vp),
      ("openid4vp://?client_id=verifier", .openid4vp),
      ("haip-vp://?client_id=verifier", .openid4vp),
      ("eu-eaap://?client_id=verifier", .openid4vp),
      ("openid-credential-offer://?credential_offer_uri=offer", .credential_offer),
      ("haip-vci://?credential_offer_uri=offer", .credential_offer),
      ("rqes://oauth/callback?code=abc&state=xyz", .rqes)
    ]

    // When
    let actions = expected.map { link, _ in URL(string: link).flatMap(controller.hasDeepLink(url:))?.action }

    // Then
    XCTAssertEqual(actions, expected.map { $0.1 })
  }

  func testHasDeepLink_WhenTheLinkStartsNoWalletFlow_ThenReturnsNothing() {
    // Given
    stub(urlSchemaController) { mock in
      when(mock.retrieveSchemas(with: any())).thenReturn([])
    }

    // When
    let result = controller.hasDeepLink(url: Self.mockedExternalUrl)

    // Then
    XCTAssertNil(result)
  }
  
  func testHasDeepLink_WhenAnRqesLinkIsTheSigningServiceCallback_ThenReturnsTheRqesAction() {
    // Given
    stub(urlSchemaController) { mock in
      when(mock.retrieveSchemas(with: any())).then { type in type == "rqes" ? ["rqes"] : [] }
    }

    // When
    let action = controller.hasDeepLink(url: URL(string: "rqes://oauth/callback?code=abc&state=xyz")!)

    // Then
    XCTAssertEqual(action?.action, .rqes)
  }

  func testHasDeepLink_WhenAnRqesLinkHasAnotherHostOrPath_ThenReturnsNothing() {
    // Given
    stub(urlSchemaController) { mock in
      when(mock.retrieveSchemas(with: any())).then { type in type == "rqes" ? ["rqes"] : [] }
    }

    // When
    let result = controller.hasDeepLink(url: URL(string: "rqes://attacker/callback?code=abc")!)

    // Then
    XCTAssertNil(result)

    // When
    let result2 = controller.hasDeepLink(url: URL(string: "rqes://oauth/elsewhere?code=abc")!)

    // Then
    XCTAssertNil(result2)
  }

  func testHasDeepLink_WhenUrlIsMalformed_ThenReturnDeepLinkActionNil() {
    // Given
    let malFormedUrl = Self.mockedMalformedUrl

    // When
    let action = controller.hasDeepLink(url: malFormedUrl)

    // Then
    XCTAssertNil(action)
  }
  
  func testHandleDeepLinkAction_WhenRouterReturnsPreAuthorizationFlow_ThenValidateCachingOfDeepLink() async {
    // Given
    stub(routerHost) { mock in
      when(mock.userIsLoggedInWithDocuments()).thenReturn(false)
    }

    // When
    await controller.handleDeepLinkAction(
      routerHost: routerHost,
      deepLinkExecutable: Self.mockedOpenId4VPDeepLinkAction
    )

    // Then
    XCTAssertNotNil(controller.getPendingDeepLinkAction())
    verify(walletKitController, never()).startSameDevicePresentation(deepLink: any())
  }

  func testHandleDeepLinkAction_WhenLoggedInAndActionIsOpenId4VPAwayFromTheDashboard_ThenKeepsTheLinkAndReturnsToTheDashboardWithoutASession() async {
    // Given
    stubHandleDeepLink(
      action: Self.mockedOpenId4VPDeepLinkAction,
      route: nil,
      isAfterAuth: true,
      isScreenForeground: false
    )
    stub(routerHost) { mock in
      when(mock.popTo(with: any(), inclusive: any())).thenDoNothing()
    }

    // When
    await controller.handleDeepLinkAction(
      routerHost: routerHost,
      deepLinkExecutable: Self.mockedOpenId4VPDeepLinkAction
    )

    // Then
    XCTAssertNotNil(controller.getPendingDeepLinkAction())
    verify(routerHost).popTo(with: equal(to: AppRoute.featureDashboardModule(.dashboard)), inclusive: equal(to: false))
    verify(routerHost, never()).push(with: any())
    verify(walletKitController, never()).startSameDevicePresentation(deepLink: any())
  }

  func testHandleDeepLinkAction_WhenLoggedInAndActionIsOpenId4VPOnTheDashboard_ThenStartsTheSessionAndPushesItsRequest() async {
    // Given
    let sessionCoordinator = RemoteSessionCoordinatorImpl(
      session: PresentationSession.fixture
    )
    let expectedRoute = AppRoute.featurePresentationModule(
      .presentationRequest(
        presentationCoordinator: sessionCoordinator,
        originator: .featureDashboardModule(.dashboard)
      )
    )
    stubHandleDeepLink(
      action: Self.mockedOpenId4VPDeepLinkAction,
      route: nil,
      isAfterAuth: true,
      isScreenForeground: true
    )
    stub(walletKitController) { mock in
      when(mock.startSameDevicePresentation(deepLink: any())).thenReturn(sessionCoordinator)
    }
    let pushed = expectation(description: "request pushed")
    stub(routerHost) { mock in
      when(mock.push(with: equal(to: expectedRoute))).then { _ in pushed.fulfill() }
    }

    // When
    await controller.handleDeepLinkAction(
      routerHost: routerHost,
      deepLinkExecutable: Self.mockedOpenId4VPDeepLinkAction
    )
    await fulfillment(of: [pushed], timeout: 2)

    // Then
    XCTAssertNil(controller.getPendingDeepLinkAction())
    verify(walletKitController).startSameDevicePresentation(deepLink: equal(to: Self.mockedOpenId4VPDeepLinkAction.link))
    verify(routerHost).push(with: equal(to: expectedRoute))
  }

  
  func testGetPendingDeepLinkAction_WhenAPresentationLinkIsKept_ThenReturnsIt() {
    // Given
    stub(urlSchemaController) { mock in
      when(mock.retrieveSchemas(with: any())).thenReturn(["eudi-openid4vp", "mdoc-openid4vp"])
    }

    // When
    controller.cacheDeepLinkURL(url: Self.mockedOpenId4VPUrl)

    // Then
    XCTAssertEqual(controller.getPendingDeepLinkAction(), Self.mockedOpenId4VPDeepLinkAction)
  }

  func testGetPendingDeepLinkAction_WhenTheKeptLinkStartsNoWalletFlow_ThenIsNil() {
    // Given
    controller.cacheDeepLinkURL(url: Self.mockedExternalUrl)

    // When
    let result = controller.getPendingDeepLinkAction()

    // Then
    XCTAssertNil(result)
  }

  func testGetPendingDeepLinkAction_WhenTheKeptLinkIsMalformed_ThenIsNil() {
    // Given
    controller.cacheDeepLinkURL(url: Self.mockedMalformedUrl)

    // When
    let result = controller.getPendingDeepLinkAction()

    // Then
    XCTAssertNil(result)
  }

  func testGetPendingDeepLinkAction_WhenNothingIsKept_ThenIsNil() {
    // When
    let result = controller.getPendingDeepLinkAction()

    // Then
    XCTAssertNil(result)
  }

  func testCacheDeepLinkURL_WhenALinkIsKept_ThenItStaysInMemoryAndIsNotPersisted() {
    // When
    controller.cacheDeepLinkURL(url: Self.mockedOpenId4VPUrl)

    // Then
    XCTAssertEqual(controller.getPendingDeepLinkAction()?.plainUrl, Self.mockedOpenId4VPUrl)
    verify(prefsController, never()).setValue(any(), forKey: any())
  }

  func testInit_WhenCreated_ThenRemovesALinkAnEarlierBuildKeptInUserDefaults() {
    // Then
    verify(prefsController).remove(forKey: equal(to: Prefs.Key.cachedDeepLink))
  }

  func testHandleDeepLinkAction_WhenLoggedInAndActionIsCredentialOfferOnTheDashboard_ThenPushesTheOfferScreen() async {
    // Given
    stubHandleDeepLink(
      action: Self.mockedCredentialOfferDeepLinkAction,
      route: nil,
      isAfterAuth: true,
      isScreenForeground: true
    )
    stub(routerHost) { mock in
      when(mock.push(with: any())).thenDoNothing()
    }

    // When
    await controller.handleDeepLinkAction(
      routerHost: routerHost,
      deepLinkExecutable: Self.mockedCredentialOfferDeepLinkAction
    )

    // Then
    XCTAssertNil(controller.getPendingDeepLinkAction())
    verify(routerHost).push(with: any())
  }

  func testHandleDeepLinkAction_WhenLoggedInAndActionIsCredentialOfferAwayFromTheDashboard_ThenKeepsTheLinkAndReturnsToTheDashboard() async {
    // Given
    stubHandleDeepLink(
      action: Self.mockedCredentialOfferDeepLinkAction,
      route: nil,
      isAfterAuth: true,
      isScreenForeground: false
    )
    stub(routerHost) { mock in
      when(mock.popTo(with: any(), inclusive: any())).thenDoNothing()
    }

    // When
    await controller.handleDeepLinkAction(
      routerHost: routerHost,
      deepLinkExecutable: Self.mockedCredentialOfferDeepLinkAction
    )

    // Then
    XCTAssertNotNil(controller.getPendingDeepLinkAction())
    verify(routerHost).popTo(with: equal(to: AppRoute.featureDashboardModule(.dashboard)), inclusive: equal(to: false))
    verify(routerHost, never()).push(with: any())
  }

  func testHandleDeepLinkAction_WhenWalletHasNoDocumentsAndCredentialOfferArrivesAwayFromAddDocument_ThenReturnsToAddDocument() async {
    // Given
    stubHandleDeepLink(
      action: Self.mockedCredentialOfferDeepLinkAction,
      route: nil,
      isAfterAuth: false,
      isScreenForeground: false
    )
    stub(routerHost) { mock in
      when(mock.userIsLoggedInWithNoDocuments()).thenReturn(true)
      when(mock.popTo(with: any(), inclusive: any())).thenDoNothing()
    }

    // When
    await controller.handleDeepLinkAction(
      routerHost: routerHost,
      deepLinkExecutable: Self.mockedCredentialOfferDeepLinkAction
    )

    // Then
    XCTAssertNotNil(controller.getPendingDeepLinkAction())
    verify(routerHost).popTo(
      with: equal(to: AppRoute.featureIssuanceModule(.issuanceAddDocument(config: NoConfig()))),
      inclusive: equal(to: false)
    )
    verify(routerHost, never()).push(with: any())
  }

  func testHandleDeepLinkAction_WhenWalletHasNoDocumentsAndCredentialOfferArrivesOnAddDocument_ThenPushesTheOfferScreen() async {
    // Given
    stubHandleDeepLink(
      action: Self.mockedCredentialOfferDeepLinkAction,
      route: nil,
      isAfterAuth: false,
      isScreenForeground: true
    )
    stub(routerHost) { mock in
      when(mock.userIsLoggedInWithNoDocuments()).thenReturn(true)
      when(mock.push(with: any())).thenDoNothing()
    }

    // When
    await controller.handleDeepLinkAction(
      routerHost: routerHost,
      deepLinkExecutable: Self.mockedCredentialOfferDeepLinkAction
    )

    // Then
    XCTAssertNil(controller.getPendingDeepLinkAction())
    verify(routerHost).push(with: any())
  }

  /// The action is `.rqes`, the user is logged in and not on the dashboard already:
  /// the link is kept and `popTo(dashboard)` is invoked.
  func testHandleDeepLinkAction_WhenRqesPendingAndUserLoggedInWithDocuments_ThenPopsToDashboard() async {
    // Given
    let pendingAction = Self.mockedRqesDeepLinkAction
    stub(routerHost) { mock in
      when(mock.userIsLoggedInWithDocuments()).thenReturn(true)
      when(mock.userIsLoggedInWithNoDocuments()).thenReturn(false)
      when(mock.isScreenForeground(with: any())).thenReturn(false)
      when(mock.popTo(with: any(), inclusive: any())).thenDoNothing()
    }

    // When
    await controller.handleDeepLinkAction(
      routerHost: routerHost,
      deepLinkExecutable: pendingAction
    )

    // Then
    XCTAssertNotNil(controller.getPendingDeepLinkAction())
    verify(routerHost).popTo(with: any(), inclusive: equal(to: false))
  }

  /// An `.rqes` action with no `code` and no `state` query item: the guard returns early.
  func testHandleDeepLinkAction_WhenRqesWithoutAuthorizationCode_ThenEarlyReturn() async {
    // Given
    let resumed = expectation(description: "signing resumed")
    resumed.isInverted = true
    let controller = makeController(resumeSigning: { _ in resumed.fulfill() })
    controller.setDocumentsLoaded()
    let url = URL(string: "rqes://oauth/callback?other=value")!
    let executable = DeepLink.Executable(
      link: URLComponents(url: url, resolvingAgainstBaseURL: true)!,
      plainUrl: url,
      action: .rqes
    )
    stub(routerHost) { mock in
      when(mock.userIsLoggedInWithDocuments()).thenReturn(true)
      when(mock.userIsLoggedInWithNoDocuments()).thenReturn(false)
      when(mock.isScreenForeground(with: any())).thenReturn(true)
    }

    // When
    await controller.handleDeepLinkAction(
      routerHost: routerHost,
      deepLinkExecutable: executable
    )

    // Then
    await fulfillment(of: [resumed], timeout: 0.5)
    XCTAssertNil(controller.getPendingDeepLinkAction())
    verify(routerHost, times(0)).push(with: any())
  }

  func testHandleDeepLinkAction_WhenRqesCarriesTheServicesAnswer_ThenTheSigningResumesWithIt() async {
    // Then
    for isCovered in [false, true] {
      let resumed = expectation(description: "signing resumed, covered: \(isCovered)")
      let answers = OSAllocatedUnfairLock<[DeepLink.RqesAuthorization]>(initialState: [])
      let controller = makeController(
        isCovered: { isCovered },
        resumeSigning: { authorization in
          answers.withLock { $0.append(authorization) }
          resumed.fulfill()
        }
      )
      controller.setDocumentsLoaded()
      stub(routerHost) { mock in
        when(mock.userIsLoggedInWithDocuments()).thenReturn(true)
        when(mock.userIsLoggedInWithNoDocuments()).thenReturn(false)
        when(mock.isScreenForeground(with: any())).thenReturn(true)
      }

      await controller.handleDeepLinkAction(
        routerHost: routerHost,
        deepLinkExecutable: Self.mockedRqesDeepLinkAction
      )

      await fulfillment(of: [resumed], timeout: 5)
      XCTAssertEqual(answers.withLock { $0 }, [DeepLink.RqesAuthorization(code: "auth-code", state: "auth-state")])
      XCTAssertNil(controller.getPendingDeepLinkAction())
    }
  }

  @MainActor
  func testHandleDeepLinkAction_WhenAPresentationLinkArrivesUnderAnotherModulesScreen_ThenIsKeptUntilTheDashboardIsVisible() async throws {
    // Given
    stub(walletKitController) { mock in
      when(mock.startSameDevicePresentation(deepLink: any()))
        .thenReturn(RemoteSessionCoordinatorImpl(session: PresentationSession.fixture))
    }

    // Then
    try await assertKeptWhileCovered(Self.mockedOpenId4VPDeepLinkAction)
  }

  @MainActor
  func testHandleDeepLinkAction_WhenAnOfferArrivesUnderAnotherModulesScreen_ThenIsKeptUntilTheDashboardIsVisible() async throws {
    // Then
    try await assertKeptWhileCovered(Self.mockedCredentialOfferDeepLinkAction)
  }

  /// The dashboard opens the kept offer once the signing has ended; a kept answer is handed over once only.
  @MainActor
  func testHandleDeepLinkAction_WhenASigningServiceAnswers_ThenOnlyAKeptAnswerIsForgotten() {
    // Given
    let offer = Self.mockedCredentialOfferDeepLinkAction
    let answer = Self.mockedRqesDeepLinkAction
    let controller = makeController(isCovered: { true })
    controller.setDocumentsLoaded()
    stub(routerHost) { mock in
      when(mock.userIsLoggedInWithDocuments()).thenReturn(true)
      when(mock.userIsLoggedInWithNoDocuments()).thenReturn(false)
      when(mock.isScreenForeground(with: any())).thenReturn(true)
    }

    // When
    controller.cacheDeepLinkURL(url: offer.plainUrl)
    controller.handleDeepLinkAction(routerHost: routerHost, deepLinkExecutable: answer)

    // Then
    XCTAssertEqual(controller.getPendingDeepLinkAction(), offer)

    // When
    controller.cacheDeepLinkURL(url: answer.plainUrl)
    controller.handleDeepLinkAction(routerHost: routerHost, deepLinkExecutable: answer)

    // Then
    XCTAssertNil(controller.getPendingDeepLinkAction())
  }

  func testHandleDeepLinkAction_WhenTheDashboardHasNotLoadedTheDocuments_ThenKeepsTheLinkForIt() async {
    // Given
    let controller = makeController()
    stub(routerHost) { mock in
      when(mock.userIsLoggedInWithDocuments()).thenReturn(true)
      when(mock.userIsLoggedInWithNoDocuments()).thenReturn(false)
      when(mock.isScreenForeground(with: any())).thenReturn(true)
    }

    // When
    await controller.handleDeepLinkAction(routerHost: routerHost, deepLinkExecutable: Self.mockedOpenId4VPDeepLinkAction)

    // Then
    XCTAssertNotNil(controller.getPendingDeepLinkAction())
    verify(walletKitController, never()).startSameDevicePresentation(deepLink: any())
    verify(routerHost, never()).push(with: any())
  }

  func testRemoveCachedDeepLinkURL_WhenALinkIsKept_ThenForgetsIt() {
    // Given
    controller.cacheDeepLinkURL(url: Self.mockedOpenId4VPUrl)

    // When
    controller.removeCachedDeepLinkURL()

    // Then
    XCTAssertNil(controller.getPendingDeepLinkAction())
  }

  func testHandleDeepLinkAction_WhenLockedAndACredentialOfferArrives_ThenKeepsItAndOpensNothing() async {
    // Then
    for isScreenForeground in [false, true] {
      controller.removeCachedDeepLinkURL()
      stub(routerHost) { mock in
        when(mock.userIsLoggedInWithDocuments()).thenReturn(false)
        when(mock.userIsLoggedInWithNoDocuments()).thenReturn(false)
        when(mock.isScreenForeground(with: any())).thenReturn(isScreenForeground)
      }

      await controller.handleDeepLinkAction(
        routerHost: routerHost,
        deepLinkExecutable: Self.mockedCredentialOfferDeepLinkAction
      )

      XCTAssertNotNil(controller.getPendingDeepLinkAction())
    }
    verify(routerHost, never()).push(with: any())
    verify(routerHost, never()).popTo(with: any(), inclusive: any())
  }

  func testHandleDeepLinkAction_WhenAPresentationLinkOpensOnTheDashboard_ThenItsRequestCarriesTheSessionJustStarted() async throws {
    // Given
    let sessionCoordinator = RemoteSessionCoordinatorImpl(session: PresentationSession.fixture)
    let pushed = expectation(description: "request pushed")
    let captor = ArgumentCaptor<AppRoute>()
    stubHandleDeepLink(action: Self.mockedOpenId4VPDeepLinkAction, route: nil, isAfterAuth: true, isScreenForeground: true)
    stub(walletKitController) { mock in
      when(mock.startSameDevicePresentation(deepLink: any())).thenReturn(sessionCoordinator)
    }
    stub(routerHost) { mock in
      when(mock.push(with: captor.capture())).then { _ in pushed.fulfill() }
    }
    controller.cacheDeepLinkURL(url: Self.mockedOpenId4VPUrl)

    // When
    await controller.handleDeepLinkAction(routerHost: routerHost, deepLinkExecutable: Self.mockedOpenId4VPDeepLinkAction)
    await fulfillment(of: [pushed], timeout: 2)

    // Then
    guard case .featurePresentationModule(.presentationRequest(let coordinator, _)) = try XCTUnwrap(captor.value) else {
      return XCTFail("Expected the presentation request")
    }
    XCTAssertTrue(coordinator as AnyObject === sessionCoordinator)
    XCTAssertNil(controller.getPendingDeepLinkAction())
  }

  @MainActor
  func testHandleDeepLinkAction_WhenAnOfferOpensOnTheDashboard_ThenItsScreenCarriesTheOfferAndReturnsToTheDashboard() throws {
    // Then
    try assertOfferRoute(hasDocuments: true, expectedSuccess: .popTo(.featureDashboardModule(.dashboard)))
  }

  @MainActor
  func testHandleDeepLinkAction_WhenAnOfferOpensWithoutDocuments_ThenItsScreenCarriesTheOfferAndOpensTheDashboard() throws {
    // Then
    try assertOfferRoute(hasDocuments: false, expectedSuccess: .push(.featureDashboardModule(.dashboard)))
  }

  func testHandleDeepLinkAction_WhenALinkReturnsToTheDashboard_ThenTheRunningPresentationIsStopped() async {
    // Given
    let stopped = expectation(description: "presentation stopped")
    stub(walletKitController) { mock in
      when(mock.stopPresentation()).then { stopped.fulfill() }
    }
    stubHandleDeepLink(
      action: Self.mockedCredentialOfferDeepLinkAction,
      route: nil,
      isAfterAuth: true,
      isScreenForeground: false
    )
    stub(routerHost) { mock in
      when(mock.popTo(with: any(), inclusive: any())).thenDoNothing()
    }

    // When
    await controller.handleDeepLinkAction(
      routerHost: routerHost,
      deepLinkExecutable: Self.mockedCredentialOfferDeepLinkAction
    )

    // Then
    await fulfillment(of: [stopped], timeout: 5)
    verify(routerHost).popTo(with: equal(to: AppRoute.featureDashboardModule(.dashboard)), inclusive: equal(to: false))
  }

}

private extension TestDeepLinkController {

  /// A controller that has not been told yet that the documents are loaded.
  func makeController(
    urlSchemaController: UrlSchemaController? = nil,
    isCovered: @escaping @MainActor @Sendable () -> Bool = { false },
    resumeSigning: @escaping @MainActor @Sendable (DeepLink.RqesAuthorization) async -> Void = { _ in }
  ) -> DeepLinkControllerImpl {
    DeepLinkControllerImpl(
      prefsController: prefsController,
      urlSchemaController: urlSchemaController ?? self.urlSchemaController,
      walletKitController: walletKitController,
      rqesCallbackUris: ["rqes://oauth/callback"],
      isCovered: isCovered,
      resumeSigning: resumeSigning
    )
  }

  /// The app's own `Wallet.plist`, read from the sources, so that a scheme removed there is noticed.
  func walletPlist() throws -> [String: Any] {
    let repository = (0..<5).reduce(URL(filePath: #filePath)) { path, _ in path.deletingLastPathComponent() }
    let plist = try Data(contentsOf: repository.appending(path: "Wallet/Wallet.plist"))
    let content = try PropertyListSerialization.propertyList(from: plist, format: nil)
    return try XCTUnwrap(content as? [String: Any])
  }

  /// The link is kept, and nothing starts, while another module's screen covers the dashboard; it opens afterwards.
  @MainActor
  func assertKeptWhileCovered(_ deepLink: DeepLink.Executable) async throws {
    let isCovered = OSAllocatedUnfairLock(initialState: true)
    let controller = makeController(isCovered: { isCovered.withLock { $0 } })
    controller.setDocumentsLoaded()
    let pushed = expectation(description: "\(deepLink.action) opened")
    stub(routerHost) { mock in
      when(mock.userIsLoggedInWithDocuments()).thenReturn(true)
      when(mock.userIsLoggedInWithNoDocuments()).thenReturn(false)
      when(mock.isScreenForeground(with: any())).thenReturn(true)
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
    }

    controller.handleDeepLinkAction(routerHost: routerHost, deepLinkExecutable: deepLink)

    let kept = try XCTUnwrap(controller.getPendingDeepLinkAction())
    XCTAssertEqual(kept, deepLink)
    verify(routerHost, never()).push(with: any())
    verify(routerHost, never()).popTo(with: any(), inclusive: any())
    verify(walletKitController, never()).startSameDevicePresentation(deepLink: any())

    isCovered.withLock { $0 = false }
    controller.handleDeepLinkAction(routerHost: routerHost, deepLinkExecutable: kept)

    await fulfillment(of: [pushed], timeout: 5)
    XCTAssertNil(controller.getPendingDeepLinkAction())
  }

  @MainActor
  func assertOfferRoute(
    hasDocuments: Bool,
    expectedSuccess: UIConfig.TwoWayNavigationType
  ) throws {
    let captor = ArgumentCaptor<AppRoute>()
    stub(routerHost) { mock in
      when(mock.userIsLoggedInWithDocuments()).thenReturn(hasDocuments)
      when(mock.userIsLoggedInWithNoDocuments()).thenReturn(!hasDocuments)
      when(mock.isScreenForeground(with: any())).thenReturn(true)
      when(mock.push(with: captor.capture())).thenDoNothing()
    }

    controller.handleDeepLinkAction(routerHost: routerHost, deepLinkExecutable: Self.mockedCredentialOfferDeepLinkAction)

    guard
      case .featureIssuanceModule(.credentialOfferRequest(let config)) = try XCTUnwrap(captor.value),
      let generic = config as? UIConfig.Generic
    else {
      return XCTFail("Expected the offer screen")
    }
    XCTAssertEqual(generic.arguments["uri"], Self.mockedCredentialOfferDeepLinkAction.plainUrl.absoluteString)
    XCTAssertEqual(generic.navigationSuccessType, expectedSuccess)
  }
  
  func stubHandleDeepLink(
    action: DeepLink.Executable,
    route: AppRoute?,
    isAfterAuth: Bool,
    isScreenForeground: Bool
  ) {
    stub(routerHost) { mock in
      when(mock.userIsLoggedInWithDocuments()).thenReturn(isAfterAuth)
    }
    stub(routerHost) { mock in
      when(mock.isScreenForeground(with: any())).thenReturn(isScreenForeground)
    }
    if let route {
      stub(routerHost) { mock in
        when(mock.push(with: route)).thenDoNothing()
      }
    }
  }
  
  static let mockedOpenId4VPUrl: URL = URL(string: "eudi-openid4vp://verifier-backend.eudiw.dev?client_id=verifier-backend.eudiw.dev&request_uri=https://verifier-backend.eudiw.dev/wallet/request.jwt/djaFqCdMw6gnx-lSE7GmNi4Yr_Tyx_FRvhsBI0b10cti-LJbIE9Djd-gjbplmv3khSWYREf-WwjolPKl0Pihvw")!
  
  static let mockedOpenId4VPDeepLinkAction = DeepLink.Executable(
    link: URLComponents(url: mockedOpenId4VPUrl, resolvingAgainstBaseURL: true)!,
    plainUrl: mockedOpenId4VPUrl,
    action: .openid4vp
  )
  
  static let mockedExternalUrl: URL = URL(string: "https://commission.europa.eu")!

  /// The schemes the app registers for each link type, as `Wallet.plist` lists them.
  static let mockedSchemas: [String: [String]] = [
    "openid4vp": ["eudi-openid4vp", "mdoc-openid4vp", "openid4vp"],
    "haip-vp": ["haip-vp"],
    "eu-eaap": ["eu-eaap"],
    "credential-offer": ["openid-credential-offer"],
    "haip-vci": ["haip-vci"],
    "rqes": ["rqes"]
  ]

  static let mockedCredentialOfferUrl: URL = URL(string: "openid-credential-offer://?credential_offer_uri=https://issuer.example/offer")!

  static let mockedCredentialOfferDeepLinkAction = DeepLink.Executable(
    link: URLComponents(url: mockedCredentialOfferUrl, resolvingAgainstBaseURL: true)!,
    plainUrl: mockedCredentialOfferUrl,
    action: .credential_offer
  )

  static let mockedRqesUrl: URL = URL(string: "rqes://oauth/callback?code=auth-code&state=auth-state")!

  static let mockedRqesDeepLinkAction = DeepLink.Executable(
    link: URLComponents(url: mockedRqesUrl, resolvingAgainstBaseURL: true)!,
    plainUrl: mockedRqesUrl,
    action: .rqes
  )

  static let mockedMalformedUrl: URL = URL(string: "not_a_valid_url")!

}
