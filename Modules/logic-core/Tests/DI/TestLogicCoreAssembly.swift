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
import Swinject
@testable import logic_business
@testable import logic_core
@testable import logic_test

final class TestLogicCoreAssembly: EudiTest {

  func testAssemble_WhenAWorkManagerIsResolvedTwice_ThenItIsTheSameInstance() {
    // Given
    let container = Container()
    LogicCoreAssembly().assemble(container: container)
    container.register(ReachabilityController.self) { _ in MockReachabilityController() }
    container.register(WalletKitController.self) { _ in MockWalletKitController() }
    container.register(WalletKitConfig.self) { _ in
      let config = MockWalletKitConfig()
      stub(config) { mock in
        when(mock.documentIssuanceConfig.get).thenReturn(
          DocumentIssuanceConfig(
            defaultCredentialOptions: CredentialOptions(credentialPolicy: .rotateUse, batchSize: 1),
            documentSpecificCredentialOptions: [:],
            reIssuanceBackgroundRule: ReIssuanceBackgroundRule(backgroundIntervalSeconds: 300)
          )
        )
      }
      return config
    }

    // When
    let revocation = container.resolve(RevocationWorkManager.self) as AnyObject?
    let reIssuance = container.resolve(ReIssuanceWorkManager.self) as AnyObject?

    // Then
    XCTAssertNotNil(revocation)
    XCTAssertNotNil(reIssuance)
    XCTAssertTrue(revocation === container.resolve(RevocationWorkManager.self) as AnyObject?)
    XCTAssertTrue(reIssuance === container.resolve(ReIssuanceWorkManager.self) as AnyObject?)
  }
}
