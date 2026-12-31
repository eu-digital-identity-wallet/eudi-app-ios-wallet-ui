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
import logic_core
import Swinject

public final class LogicUiAssembly: Assembly {

  public init() {}

  public func assemble(container: Container) {
    container.register(ConfigUiLogic.self) { _ in
      ConfigUiLogicImpl(themeConfiguration: .default)
    }
    .inObjectScope(ObjectScope.container)

    container.register(UrlSchemaController.self) { _ in
      UrlSchemaControllerImpl()
    }
    .inObjectScope(ObjectScope.transient)

    container.register(DeepLinkController.self) { r in
      let coveringScreenModules = r.force(ConfigUiLogic.self).coveringScreenModules
      return DeepLinkControllerImpl(
        prefsController: r.force(PrefsController.self),
        urlSchemaController: r.force(UrlSchemaController.self),
        walletKitController: r.force(WalletKitController.self),
        rqesCallbackUris: r.force(ConfigLogic.self).rqesConfig.rssps.map(\.authFlowRedirectionURI),
        isCovered: {
          UIApplication.shared.isWalletCovered(byModules: coveringScreenModules, ignoringClosingScreens: true)
        }
      )
    }
    .inObjectScope(ObjectScope.container)

    container.register(UserInteractionController.self) { _ in
      UserInteractionControllerImpl()
    }
    .inObjectScope(ObjectScope.container)

    container.register(ScreenCaptureController.self) { r in
      ScreenCaptureControllerImpl(isEnabled: r.force(ConfigUiLogic.self).hideContentWhileCaptured)
    }
    .inObjectScope(ObjectScope.container)
  }
}
