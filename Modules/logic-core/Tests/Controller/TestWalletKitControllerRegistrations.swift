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
import Cuckoo
@testable import logic_core
@testable import logic_test

final class TestWalletKitControllerRegistrations: EudiTest {

  private var documentRegistrationManager: MockDocumentRegistrationManager!
  private var controller: WalletKitControllerImpl!

  override func setUp() {
    super.setUp()
    documentRegistrationManager = MockDocumentRegistrationManager()
    controller = TestWalletKitControllerOffer.makeController(
      issuer: "https://issuer.example",
      deferredIssuanceStorageController: StubDeferredIssuanceStorageController(),
      documentRegistrationManager: documentRegistrationManager
    )
  }

  override func tearDown() {
    controller = nil
    documentRegistrationManager = nil
    super.tearDown()
  }

  func testRemoveRevokedDocuments_WhenSeveralRecordsAreRemoved_ThenTheRegistrationsAreUpdatedOnce() async throws {
    // When
    try await controller.removeRevokedDocuments(with: ["a", "b", "c"])

    // Then
    verify(documentRegistrationManager, times(1)).reconcile(desired: any())
  }

  func testFetchDocuments_WhenDocumentsAreRead_ThenTheRegistrationsAreLeft() async {
    // When
    let documents = await controller.fetchDocuments(with: ["a"])

    // Then
    XCTAssertTrue(documents.isEmpty)
    verify(documentRegistrationManager, never()).reconcile(desired: any())
  }

  func testReconcileRegistrations_WhenTheCallerIsCancelled_ThenTheRegistrationsAreStillUpdated() async throws {
    // Given
    let controller = try XCTUnwrap(controller)
    let caller = Task { await controller.reconcileRegistrations() }

    // When
    caller.cancel()
    await caller.value

    // Then
    verify(documentRegistrationManager, times(1)).reconcile(desired: any())
  }
}
