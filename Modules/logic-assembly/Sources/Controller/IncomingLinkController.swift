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
import Foundation
import logic_ui
import logic_core

/// Takes a link that opens the wallet, as the Android wallet's host activity does.
public protocol IncomingLinkController {
  /// Applies the lock timeouts, then opens the link or keeps it for after login (`DeepLinkController`). While the
  /// wallet is being reset, or its reset screen is open, the link is dropped, so that none opens after onboarding.
  @MainActor func handleLink(url: URL)
}

/// The `IncomingLinkController` of the app, registered once per process. Like `SessionLockControllerImpl`, its work
/// runs on the main actor.
final class IncomingLinkControllerImpl: IncomingLinkController {

  private let routerHost: RouterHost
  private let deepLinkController: DeepLinkController
  private let sessionLockController: SessionLockController
  private let resetStatusProvider: WalletResetStatusProvider

  init(
    routerHost: RouterHost,
    deepLinkController: DeepLinkController,
    sessionLockController: SessionLockController,
    resetStatusProvider: WalletResetStatusProvider
  ) {
    self.routerHost = routerHost
    self.deepLinkController = deepLinkController
    self.sessionLockController = sessionLockController
    self.resetStatusProvider = resetStatusProvider
  }

  @MainActor
  func handleLink(url: URL) {
    guard
      !resetStatusProvider.isResetting,
      !routerHost.isScreenOnBackStack(with: .featureDashboardModule(.walletReset))
    else { return }
    sessionLockController.willHandleLink()
    if let deepLink = deepLinkController.hasDeepLink(url: url) {
      deepLinkController.handleDeepLinkAction(
        routerHost: routerHost,
        deepLinkExecutable: deepLink
      )
    }
  }
}
