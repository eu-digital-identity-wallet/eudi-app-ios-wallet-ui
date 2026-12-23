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
import logic_business
import logic_storage
import logic_api

public final class LogicCoreAssembly: Assembly {

  public init() {}

  public func assemble(container: Container) {
    container.register(WalletKitConfig.self) { r in
      WalletKitConfigImpl(
        configLogic: r.force(ConfigLogic.self),
        transactionLogger: r.force(TransactionLogger.self),
        walletKitAttestationProvider: r.force(WalletKitAttestationProvider.self),
        prefsController: r.force(PrefsController.self)
      )
    }
    .inObjectScope(ObjectScope.container)

    container.register(DocumentRegistrationManager.self) { _ in
      if #available(iOS 26.0, *) {
        return DocumentRegistrationManagerImpl()
      } else {
        return DocumentRegistrationManagerNoOp()
      }
    }
    .inObjectScope(ObjectScope.container)

    container.register(WalletKitController.self) { r in
      WalletKitControllerImpl(
        walletKitConfig: r.force(WalletKitConfig.self),
        configLogic: r.force(ConfigLogic.self),
        keyChainController: r.force(KeyChainController.self),
        sessionCoordinatorHolder: r.force(SessionCoordinatorHolder.self),
        bookmarkStorageController: r.force((any BookmarkStorageController).self),
        transactionLogStorageController: r.force((any TransactionLogStorageController).self),
        revokedDocumentStorageController: r.force((any RevokedDocumentStorageController).self),
        failedReIssuedDocStorageController: r.force((any FailedReIssuedDocStorageController).self),
        statusRefreshFailureStorageController: r.force((any StatusRefreshFailureStorageController).self),
        deferredIssuanceStorageController: r.force((any DeferredIssuanceStorageController).self),
        storageEraseController: r.force(StorageEraseController.self),
        networkSessionProvider: r.force((any NetworkSessionProvider).self),
        documentRegistrationManager: r.force((any DocumentRegistrationManager).self),
        prefsController: r.force(PrefsController.self),
        registrationCheckProvider: r.force(RegistrationCheckProvider.self)
      )
    }
    .inObjectScope(ObjectScope.container)

    container.register(WalletKitTrustMarkController.self) { r in
      WalletKitTrustMarkControllerImpl(
        walletKitController: r.force(WalletKitController.self)
      )
    }
    .inObjectScope(ObjectScope.transient)

    container.register(WalletProviderAttestationConfig.self) { r in
      WalletProviderAttestationConfigImpl(
        configLogic: r.force(ConfigLogic.self)
      )
    }
    .inObjectScope(ObjectScope.container)

    container.register(RegistrationCheckProvider.self) { _ in
      RegistrationCheckProviderImpl()
    }
    .inObjectScope(ObjectScope.container)

    container.register(TransactionLogger.self) { r in
      WalletKitTransactionLogControllerImpl(
        transactionLogStorageController: r.force((any TransactionLogStorageController).self),
        registrationCheckProvider: r.force(RegistrationCheckProvider.self)
      )
    }
    .inObjectScope(ObjectScope.graph)

    container.register(RevocationWorkManager.self) { r in
      RevocationWorkManagerImpl(
        configLogic: r.force(WalletKitConfig.self),
        walletKitController: r.force(WalletKitController.self)
      )
    }
    .inObjectScope(ObjectScope.container)

    container.register(ReIssuanceWorkManager.self) { r in
      ReIssuanceWorkManagerImpl(
        configLogic: r.force(WalletKitConfig.self),
        walletKitController: r.force(WalletKitController.self),
        revocationWorkManager: r.force(RevocationWorkManager.self),
        reachabilityController: r.force(ReachabilityController.self)
      )
    }
    .inObjectScope(ObjectScope.container)

    container.register(DeferredIssuanceWorkManager.self) { r in
      DeferredIssuanceWorkManagerImpl(
        walletKitController: r.force(WalletKitController.self),
        storageController: r.force((any DeferredIssuanceStorageController).self),
        revocationWorkManager: r.force(RevocationWorkManager.self),
        schedule: DeferredIssuanceSchedule(config: r.force(WalletKitConfig.self).deferredIssuanceConfig),
        sessionStatusProvider: r.force(WalletSessionStatusProvider.self)
      )
    }
    .inObjectScope(ObjectScope.container)

    container.register(WalletResetStatusProvider.self) { _ in
      WalletResetStatusProviderImpl()
    }
    .inObjectScope(ObjectScope.container)

    container.register(WalletSessionStatusProvider.self) { _ in
      WalletSessionStatusProviderImpl()
    }
    .inObjectScope(ObjectScope.container)

    container.register(WalletWorkScheduler.self) { r in
      WalletWorkSchedulerImpl(
        revocationWorkManager: r.force(RevocationWorkManager.self),
        reIssuanceWorkManager: r.force(ReIssuanceWorkManager.self),
        deferredIssuanceWorkManager: r.force(DeferredIssuanceWorkManager.self),
        stopTimeout: r.force(WalletKitConfig.self).workerStopTimeoutSeconds,
        resetStatusProvider: r.force(WalletResetStatusProvider.self)
      )
    }
    .inObjectScope(ObjectScope.container)

    container.register(WalletKitAttestationProvider.self) { r in
      WalletKitAttestationProviderImpl(
        with: r.force(WalletAttestationRepository.self),
        and: r.force(WalletProviderAttestationConfig.self)
      )
    }
    .inObjectScope(ObjectScope.graph)

    container.register(ProximitySessionCoordinator.self) { _, session in
      ProximitySessionCoordinatorImpl(session: session)
    }
    .inObjectScope(ObjectScope.transient)

    container.register(RemoteSessionCoordinator.self) { _, session in
      RemoteSessionCoordinatorImpl(session: session)
    }
    .inObjectScope(ObjectScope.transient)

    container.register(SessionCoordinatorHolder.self) { _ in
      SessionCoordinatorHolderImpl()
    }
    .inObjectScope(ObjectScope.transient)
  }
}
