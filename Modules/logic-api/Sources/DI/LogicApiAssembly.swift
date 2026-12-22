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
import Swinject

public final class LogicApiAssembly: Assembly {

  public init() {}

  public func assemble(container: Container) {

    container.register(NetworkConfig.self) { _ in
      NetworkConfigImpl()
    }
    .inObjectScope(ObjectScope.container)

    container.register(NetworkSessionProvider.self) { r in
      NetworkSessionProviderImpl(networkConfig: r.force(NetworkConfig.self))
    }
    .inObjectScope(ObjectScope.container)

    container.register(NetworkManager.self) { r in
      NetworkManagerImpl(with: r.force(NetworkSessionProvider.self))
    }
    .inObjectScope(ObjectScope.transient)

    container.register(WalletAttestationRepository.self) { r in
      WalletAttestationRepositoryImpl(networkManager: r.force(NetworkManager.self))
    }
    .inObjectScope(ObjectScope.transient)
  }
}
