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
import MdocDataModel18013
import logic_business
@testable import logic_core
@testable import logic_test

final class TestWalletKitControllerDocuments: EudiTest {

  func testIsDocumentLowOnCredentials_WhenOneSingleUseCopyIsLeft_ThenIsLow() async throws {
    // Given
    let controller = makeController()

    // When
    let results = [
      await controller.isDocumentLowOnCredentials(document: try document(policy: .oneTimeUse, remaining: 0)),
      await controller.isDocumentLowOnCredentials(document: try document(policy: .oneTimeUse, remaining: 1)),
      await controller.isDocumentLowOnCredentials(document: try document(policy: .oneTimeUse, remaining: 2))
    ]

    // Then
    XCTAssertEqual(results, [true, true, false])
  }

  func testIsDocumentLowOnCredentials_WhenTheCopiesCannotRunOut_ThenIsNotLow() async throws {
    // Given
    let controller = makeController()

    // When
    let results = [
      await controller.isDocumentLowOnCredentials(document: try document(policy: .rotateUse, remaining: 1)),
      await controller.isDocumentLowOnCredentials(document: StubDocument.make(id: "pid", credentialPolicy: .oneTimeUse)),
      await controller.isDocumentLowOnCredentials(document: nil)
    ]

    // Then
    XCTAssertEqual(results, [false, false, false])
  }

  func testGetDynamicIssuancePendingData_WhenNoSharingIsPending_ThenReturnsNone() async {
    // Given
    let keyChainController = makeKeyChainController(pendingUrl: nil)
    let controller = makeController(keyChainController: keyChainController)

    // When
    let pendingData = await controller.getDynamicIssuancePendingData()

    // Then
    XCTAssertNil(pendingData)
    verify(keyChainController, never()).removeObject(key: any())
  }

  func testGetDynamicIssuancePendingData_WhenItsDocumentIsGone_ThenTheKeptAddressIsStillUsedUp() async {
    // Given
    let keyChainController = makeKeyChainController(pendingUrl: "https://issuer.example/continue")
    let controller = makeController(keyChainController: keyChainController)

    // When
    let pendingData = await controller.getDynamicIssuancePendingData()

    // Then
    XCTAssertNil(pendingData)
    verify(keyChainController, times(1)).removeObject(key: pendingUrlKey())
  }
}

private extension TestWalletKitControllerDocuments {

  func makeController(
    keyChainController: MockKeyChainController = MockKeyChainController()
  ) -> WalletKitControllerImpl {
    TestWalletKitControllerOffer.makeController(
      issuer: "https://issuer.example",
      deferredIssuanceStorageController: StubDeferredIssuanceStorageController(),
      keyChainController: keyChainController
    )
  }

  /// A keychain that holds `pendingUrl` as the address an issuance continues at.
  func makeKeyChainController(pendingUrl: String?) -> MockKeyChainController {
    let keyChainController = MockKeyChainController()
    stub(keyChainController) { mock in
      when(mock.getValue(key: pendingUrlKey())).thenReturn(pendingUrl)
      when(mock.removeObject(key: any())).thenDoNothing()
    }
    return keyChainController
  }

  /// Matches the key under which the wallet keeps the address.
  func pendingUrlKey() -> ParameterMatcher<KeyChainWrapper> {
    ParameterMatcher { $0.value == "dynamicIssuancePendingUrl" }
  }

  func document(policy: CredentialPolicy, remaining: Int) throws -> any DocClaimsDecodable {
    StubDocument.make(
      id: "pid",
      credentialsUsageCounts: try CredentialsUsageCounts(total: 5, remaining: remaining),
      credentialPolicy: policy
    )
  }
}
