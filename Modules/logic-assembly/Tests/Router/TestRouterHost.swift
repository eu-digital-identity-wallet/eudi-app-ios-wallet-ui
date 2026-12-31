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
@testable import logic_assembly
@testable import logic_authentication
@testable import logic_ui
@testable import logic_test

final class TestRouterHost: EudiTest {

  private var configUiLogic: MockConfigUiLogic!
  private var analyticsController: MockAnalyticsController!
  private var sessionController: MockSessionController!

  private let dashboard = AppRoute.featureDashboardModule(.dashboard)
  private let settings = AppRoute.featureDashboardModule(.settingsMenu)
  private let login = AppRoute.featureCommonModule(.biometry(config: NoConfig()))

  override func setUp() {
    super.setUp()
    configUiLogic = MockConfigUiLogic(themeConfiguration: .default)
    analyticsController = MockAnalyticsController()
    sessionController = MockSessionController()
    stub(configUiLogic) { mock in
      when(mock.dashboardRoute.get).thenReturn(AppRoute.featureDashboardModule(.dashboard))
      when(mock.issuanceRoute.get).thenReturn(AppRoute.featureIssuanceModule(.issuanceAddDocument(config: NoConfig())))
      when(mock.loginRouteKeys.get).thenReturn(["Startup", "Biometry"])
      when(mock.protectedFlowRouteKeys.get).thenReturn(["Biometry"])
    }
    stub(analyticsController) { mock in
      when(mock.logScreen(screen: any(), arguments: any())).thenDoNothing()
    }
  }

  override func tearDown() {
    configUiLogic = nil
    analyticsController = nil
    sessionController = nil
    super.tearDown()
  }

  @MainActor
  func testUserIsLoggedInWithDocuments_WhenTheDashboardIsOnThePath_ThenNeedsAnUnlockedSession() {
    // Given
    let host = makeHost(isUnlocked: true)
    host.push(with: dashboard)

    // When
    let result = host.userIsLoggedInWithDocuments()

    // Then
    XCTAssertTrue(result)

    // When
    stubSession(isUnlocked: false)

    // Then
    XCTAssertFalse(host.userIsLoggedInWithDocuments())
  }

  @MainActor
  func testUserIsLoggedInWithNoDocuments_WhenAddDocumentIsOnThePath_ThenNeedsAnUnlockedSession() {
    // Given
    let host = makeHost(isUnlocked: true)
    host.push(with: .featureIssuanceModule(.issuanceAddDocument(config: NoConfig())))

    // When
    let result = host.userIsLoggedInWithNoDocuments()

    // Then
    XCTAssertTrue(result)

    // When
    stubSession(isUnlocked: false)

    // Then
    XCTAssertFalse(host.userIsLoggedInWithNoDocuments())
  }

  @MainActor
  func testPush_WhenLocked_ThenOpensOnlyALoginScreen() {
    // Given
    let host = makeHost(isUnlocked: false)

    // When
    host.push(with: dashboard)

    // Then
    XCTAssertNil(host.getCurrentScreen())

    // When
    host.push(with: login)

    // Then
    XCTAssertEqual(host.getCurrentScreen(), login)
  }

  @MainActor
  func testRequireLoginIfLocked_WhenLockedWithAWalletScreenOnThePath_ThenClearsThePath() {
    // Given
    let host = makeHost(isUnlocked: true)
    host.push(with: dashboard)

    // When
    stubSession(isUnlocked: false)
    host.requireLoginIfLocked()

    // Then
    XCTAssertNil(host.getCurrentScreen())
  }

  @MainActor
  func testRequireLoginIfLocked_WhenUnlocked_ThenKeepsThePath() {
    // Given
    let host = makeHost(isUnlocked: true)
    host.push(with: dashboard)

    // When
    host.requireLoginIfLocked()

    // Then
    XCTAssertEqual(host.getCurrentScreen(), dashboard)
  }

  @MainActor
  func testRequireLoginIfLocked_WhenOnlyLoginScreensAreOnThePath_ThenKeepsThem() {
    // Given
    let host = makeHost(isUnlocked: false)
    host.push(with: login)

    // When
    host.requireLoginIfLocked()

    // Then
    XCTAssertEqual(host.getCurrentScreen(), login)
  }

  @MainActor
  func testIsInProtectedFlow_WhenAProtectedScreenFollowsAScreenPastLogin_ThenIsTrue() async {
    // Given
    let host = makeHost(isUnlocked: true)
    XCTAssertFalse(host.isInProtectedFlow())

    // When
    await open([dashboard, login], in: host)

    // Then
    XCTAssertTrue(host.isInProtectedFlow())
  }

  @MainActor
  func testIsInProtectedFlow_WhenLoginIsAllThePathHolds_ThenIsFalse() {
    // Given
    let host = makeHost(isUnlocked: true)

    host.push(with: login)

    // When
    let result = host.isInProtectedFlow()

    // Then
    XCTAssertFalse(result)
  }

  @MainActor
  func testPop_WhenThePathIsEmpty_ThenDoesNothing() {
    // Given
    let host = makeHost(isUnlocked: true)

    // When
    host.pop()

    // Then
    XCTAssertNil(host.getCurrentScreen())
  }

  @MainActor
  func testPop_WhenAScreenIsUnderneath_ThenItComesBack() async {
    // Given
    let host = makeHost(isUnlocked: true)
    await open([dashboard, settings], in: host)

    // When
    host.pop()

    // Then
    XCTAssertEqual(host.getCurrentScreen(), dashboard)
    XCTAssertFalse(host.isScreenOnBackStack(with: settings))
  }

  @MainActor
  func testPopTo_WhenTheScreenIsOnThePath_ThenEverythingAboveItGoes() async {
    // Given
    let host = makeHost(isUnlocked: true)
    await open([dashboard, settings, login], in: host)

    // When
    host.popTo(with: dashboard)

    // Then
    XCTAssertEqual(host.getCurrentScreen(), dashboard)
    XCTAssertFalse(host.isScreenOnBackStack(with: settings))
  }

  @MainActor
  func testPopTo_WhenInclusive_ThenTheScreenGoesToo() async {
    // Given
    let host = makeHost(isUnlocked: true)
    await open([dashboard, settings, login], in: host)

    // When
    host.popTo(with: settings, inclusive: true)

    // Then
    XCTAssertEqual(host.getCurrentScreen(), dashboard)
    XCTAssertFalse(host.isScreenOnBackStack(with: settings))
  }

  @MainActor
  func testPopTo_WhenTheScreenIsAlreadyInFront_ThenThePathStays() async {
    // Given
    let host = makeHost(isUnlocked: true)
    await open([dashboard, settings], in: host)

    // When
    host.popTo(with: settings)

    // Then
    XCTAssertEqual(host.getCurrentScreen(), settings)
    XCTAssertTrue(host.isScreenOnBackStack(with: dashboard))
  }

  @MainActor
  func testPopTo_WhenTheScreenIsNotOnThePath_ThenThePathStays() async {
    // Given
    let host = makeHost(isUnlocked: true)
    await open([dashboard], in: host)

    // When
    host.popTo(with: settings)

    // Then
    XCTAssertEqual(host.getCurrentScreen(), dashboard)
  }

  @MainActor
  func testPopTo_WhenTheScreenIsStartup_ThenThePathIsEmpty() async {
    // Given
    let host = makeHost(isUnlocked: true)
    await open([dashboard, settings], in: host)

    // When
    host.popTo(with: .featureStartupModule(.startup))

    // Then
    XCTAssertNil(host.getCurrentScreen())
  }

  @MainActor
  func testPush_WhenSeveralFollowANavigation_ThenOnlyTheLastOneRunsAfterIt() async {
    // Given
    let host = makeHost(isUnlocked: true)
    host.push(with: dashboard)

    // When
    host.push(with: settings)
    host.push(with: login)

    // Then
    XCTAssertEqual(host.getCurrentScreen(), dashboard)

    // When
    await waitUntil { host.isScreenForeground(with: login) }

    // Then
    XCTAssertEqual(host.getCurrentScreen(), login)
    XCTAssertFalse(host.isScreenOnBackStack(with: settings))
  }

  @MainActor
  func testPush_WhenTheWalletLocksWhileItWaits_ThenTheScreenDoesNotOpen() async {
    // Given
    let host = makeHost(isUnlocked: true)
    host.push(with: login)
    host.push(with: dashboard)

    // When
    stubSession(isUnlocked: false)
    await waitForQueuedNavigation()

    // Then
    XCTAssertEqual(host.getCurrentScreen(), login)
  }

  /// The signing SDK's screen, a sheet or a dialog may still be closing when a link opens its screen.
  @MainActor
  func testPush_WhenAPresentedScreenIsClosing_ThenTheScreenOpensOnceItHasGone() async {
    // Given
    let isClosing = OSAllocatedUnfairLock(initialState: true)
    let host = makeHost(isUnlocked: true, isScreenClosing: { isClosing.withLock { $0 } })

    // When
    host.push(with: dashboard)
    await waitForQueuedNavigation()

    // Then
    XCTAssertNil(host.getCurrentScreen())

    // When
    isClosing.withLock { $0 = false }
    await waitUntil { host.isScreenForeground(with: dashboard) }
    await waitForQueuedNavigation()

    // Then
    XCTAssertEqual(host.getCurrentScreen(), dashboard)
    verify(analyticsController, times(1)).logScreen(screen: any(), arguments: any())
  }

  @MainActor
  func testPush_WhenTheWalletLocksWhileAPresentedScreenIsClosing_ThenTheScreenDoesNotOpen() async {
    // Given
    let isClosing = OSAllocatedUnfairLock(initialState: true)
    let host = makeHost(isUnlocked: true, isScreenClosing: { isClosing.withLock { $0 } })
    host.push(with: dashboard)

    // When
    stubSession(isUnlocked: false)
    isClosing.withLock { $0 = false }
    await waitForQueuedNavigation()

    // Then
    XCTAssertNil(host.getCurrentScreen())
  }

  @MainActor
  func testRestartAtStartup_WhenANavigationWaits_ThenItDoesNotRun() async {
    // Given
    let host = makeHost(isUnlocked: true)
    host.push(with: dashboard)
    host.push(with: settings)

    // When
    host.restartAtStartup()
    await waitForQueuedNavigation()

    // Then
    XCTAssertNil(host.getCurrentScreen())
  }
}

private extension TestRouterHost {

  /// Opens `routes` one after the other, each once the navigation before it has finished.
  @MainActor
  func open(_ routes: [AppRoute], in host: RouterHostImpl) async {
    for route in routes {
      host.push(with: route)
      await waitUntil { host.isScreenForeground(with: route) }
      XCTAssertEqual(host.getCurrentScreen(), route)
    }
    await waitForQueuedNavigation()
  }

  @MainActor
  func waitUntil(seconds: TimeInterval = 1, _ condition: () -> Bool) async {
    for _ in 0..<Int(seconds / 0.02) where !condition() {
      try? await Task.sleep(seconds: 0.02)
    }
  }

  /// Waits far longer than `lockInterval`, after which a queued navigation has run.
  @MainActor
  func waitForQueuedNavigation() async {
    try? await Task.sleep(seconds: 0.1)
  }

  @MainActor
  func makeHost(
    isUnlocked: Bool,
    isScreenClosing: @escaping @MainActor () -> Bool = { false }
  ) -> RouterHostImpl {
    stubSession(isUnlocked: isUnlocked)
    return RouterHostImpl(
      uiConfigLogic: configUiLogic,
      analyticsController: analyticsController,
      sessionController: sessionController,
      lockInterval: 5,
      isScreenClosing: isScreenClosing
    )
  }

  func stubSession(isUnlocked: Bool) {
    stub(sessionController) { mock in
      when(mock.isUnlocked.get).thenReturn(isUnlocked)
    }
  }
}
