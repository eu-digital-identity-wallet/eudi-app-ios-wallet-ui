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
import Swinject

public final class LogicAssemblyModule: Assembly {

  public init() {}

  public func assemble(container: Container) {
    container.register(RouterHost.self) { r in
      RouterHostImpl(
        uiConfigLogic: r.force(ConfigUiLogic.self),
        analyticsController: r.force(AnalyticsController.self),
        sessionController: r.force(SessionController.self)
      )
    }
    .inObjectScope(ObjectScope.container)

    container.register(SessionLockController.self) { r in
      let coveringScreenModules = r.force(ConfigUiLogic.self).coveringScreenModules
      return SessionLockControllerImpl(
        sessionController: r.force(SessionController.self),
        routerHost: r.force(RouterHost.self),
        userInteractionController: r.force(UserInteractionController.self),
        walletKitController: r.force(WalletKitController.self),
        sessionStatusProvider: r.force(WalletSessionStatusProvider.self),
        isCovered: { UIApplication.shared.isWalletCovered(byModules: coveringScreenModules) }
      )
    }
    .inObjectScope(ObjectScope.container)

    container.register(IncomingLinkController.self) { r in
      IncomingLinkControllerImpl(
        routerHost: r.force(RouterHost.self),
        deepLinkController: r.force(DeepLinkController.self),
        sessionLockController: r.force(SessionLockController.self),
        resetStatusProvider: r.force(WalletResetStatusProvider.self)
      )
    }
    .inObjectScope(ObjectScope.container)
  }
}
