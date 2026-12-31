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
@testable import logic_assembly
@testable import logic_core
@testable import logic_ui
@testable import logic_test

final class TestIncomingLinkController: EudiTest {

  private var routerHost: MockRouterHost!
  private var deepLinkController: MockDeepLinkController!
  private var sessionLockController: MockSessionLockController!
  private var resetStatusProvider: MockWalletResetStatusProvider!
  private var calls: RecordingCallLog!

  private let url = URL(string: "eudi-openid4vp://verifier.example.com?client_id=verifier")!

  override func setUp() {
    super.setUp()
    routerHost = MockRouterHost()
    deepLinkController = MockDeepLinkController()
    sessionLockController = MockSessionLockController()
    resetStatusProvider = MockWalletResetStatusProvider()
    calls = RecordingCallLog()
    let calls = calls!
    let deepLink = DeepLink.Executable(
      link: URLComponents(url: url, resolvingAgainstBaseURL: true)!,
      plainUrl: url,
      action: .openid4vp
    )
    stub(routerHost) { mock in
      when(mock.isScreenOnBackStack(with: any())).thenReturn(false)
    }
    stub(deepLinkController) { mock in
      when(mock.hasDeepLink(url: any())).then { _ in calls.record("hasDeepLink"); return deepLink }
      when(mock.handleDeepLinkAction(routerHost: any(), deepLinkExecutable: any())).then { _, executable in
        calls.record("handleDeepLinkAction(\(executable.plainUrl))")
      }
    }
    stub(sessionLockController) { mock in
      when(mock.willHandleLink()).then { calls.record("willHandleLink") }
    }
    stub(resetStatusProvider) { mock in
      when(mock.isResetting.get).thenReturn(false)
    }
  }

  override func tearDown() {
    routerHost = nil
    deepLinkController = nil
    sessionLockController = nil
    resetStatusProvider = nil
    calls = nil
    super.tearDown()
  }

  @MainActor
  func testHandleLink_WhenALinkOpensTheWallet_ThenAppliesTheTimeoutBeforeTheLinkIsRead() {
    // Given
    let controller = makeController()

    // When
    controller.handleLink(url: url)

    // Then
    XCTAssertEqual(calls.entries, ["willHandleLink", "hasDeepLink", "handleDeepLinkAction(\(url))"])
  }

  @MainActor
  func testHandleLink_WhenTheLinkIsNotOneOfTheWallets_ThenOnlyAppliesTheTimeout() {
    // Given
    stub(deepLinkController) { mock in
      when(mock.hasDeepLink(url: any())).thenReturn(nil)
    }
    let controller = makeController()

    // When
    controller.handleLink(url: url)

    // Then
    XCTAssertEqual(calls.entries, ["willHandleLink"])
  }

  @MainActor
  func testHandleLink_WhenTheWalletIsBeingReset_ThenDropsTheLink() {
    // Given
    stub(resetStatusProvider) { mock in
      when(mock.isResetting.get).thenReturn(true)
    }
    let controller = makeController()

    // When
    controller.handleLink(url: url)

    // Then
    XCTAssertTrue(calls.entries.isEmpty)
  }

  @MainActor
  func testHandleLink_WhenTheResetScreenIsOpen_ThenDropsTheLink() {
    // Given
    stub(routerHost) { mock in
      when(mock.isScreenOnBackStack(with: any())).then { $0.info.key == "WalletReset" }
    }
    let controller = makeController()

    // When
    controller.handleLink(url: url)

    // Then
    XCTAssertTrue(calls.entries.isEmpty)
  }

  @MainActor
  func testHandleLink_WhenTheResetHasEnded_ThenTheNextLinkOpens() {
    // Given
    stub(resetStatusProvider) { mock in
      when(mock.isResetting.get).thenReturn(true, false)
    }
    let controller = makeController()

    // When
    controller.handleLink(url: url)
    controller.handleLink(url: url)

    // Then
    XCTAssertEqual(calls.entries, ["willHandleLink", "hasDeepLink", "handleDeepLinkAction(\(url))"])
  }
}

private extension TestIncomingLinkController {

  func makeController() -> IncomingLinkControllerImpl {
    IncomingLinkControllerImpl(
      routerHost: routerHost,
      deepLinkController: deepLinkController,
      sessionLockController: sessionLockController,
      resetStatusProvider: resetStatusProvider
    )
  }
}
