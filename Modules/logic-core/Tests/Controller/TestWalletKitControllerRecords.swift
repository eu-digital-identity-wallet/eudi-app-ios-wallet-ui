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
import logic_storage
@testable import logic_core
@testable import logic_test

final class TestWalletKitControllerRecords: EudiTest {

  func testOpenRecords_WhenTheStoreCannotBeOpened_ThenThrowsAndChangesNothing() async {
    // Given
    let store = RecordingStorageEraseController(fails: true)
    let controller = makeController(store: store)

    // When
    do {
      try await controller.openRecords()
      XCTFail("Expected the records not to open")
    } catch {}

    // Then
    let calls = await store.calls
    XCTAssertEqual(calls, [.open])
  }

  func testReplaceUnreadableRecords_WhenTheUserAgreed_ThenReplacesTheStore() async throws {
    // Given
    let store = RecordingStorageEraseController()
    let controller = makeController(store: store)

    // When
    try await controller.replaceUnreadableRecords()

    // Then
    let calls = await store.calls
    XCTAssertEqual(calls, [.replaceUnreadable])
  }

  func testDeleteAllRecords_WhenARecordCannotBeDeleted_ThenStillErasesTheStore() async throws {
    // Given
    let store = RecordingStorageEraseController()
    let deferredIssuances = StubDeferredIssuanceStorageController()
    await deferredIssuances.setFailsWrites(true)
    let controller = makeController(store: store, deferredIssuances: deferredIssuances)

    // When
    try await controller.deleteAllRecords()

    // Then
    let calls = await store.calls
    XCTAssertEqual(calls, [.erase])
  }

  func testDeleteAllRecords_WhenTheStoreCannotBeErased_ThenThrows() async {
    // Given
    let controller = makeController(store: RecordingStorageEraseController(fails: true))

    // When
    do {
      try await controller.deleteAllRecords()

      // Then
      XCTFail("Expected the reset of the records to fail")
    } catch {
      XCTAssertTrue(error is RecordingStorageEraseController.StoreFailure)
    }
  }

  func testFetchTransactionLogs_WhenTheHistoryIsEmpty_ThenReturnsNoLogs() async throws {
    // Given
    let controller = makeController(history: StubTransactionLogStorageController(failure: .itemsNotFound))

    // When
    let logs = try await controller.fetchTransactionLogs()

    // Then
    XCTAssertTrue(logs.isEmpty)
  }

  func testFetchTransactionLogs_WhenTheReadFails_ThenThrows() async {
    // Given
    let controller = makeController(history: StubTransactionLogStorageController(failure: .itemNotFound))

    // When
    do {
      _ = try await controller.fetchTransactionLogs()

      // Then
      XCTFail("Expected the read error")
    } catch {
      XCTAssertNotNil(error as? WalletCoreError)
    }
  }
}

private extension TestWalletKitControllerRecords {

  func makeController(
    store: RecordingStorageEraseController,
    deferredIssuances: StubDeferredIssuanceStorageController = StubDeferredIssuanceStorageController()
  ) -> WalletKitControllerImpl {
    TestWalletKitControllerOffer.makeController(
      issuer: "https://issuer.example",
      deferredIssuanceStorageController: deferredIssuances,
      storageEraseController: store
    )
  }

  func makeController(history: StubTransactionLogStorageController) -> WalletKitControllerImpl {
    TestWalletKitControllerOffer.makeController(
      issuer: "https://issuer.example",
      deferredIssuanceStorageController: StubDeferredIssuanceStorageController(),
      transactionLogStorageController: history
    )
  }

  /// A history whose reads all end in `failure`, as the store ends them; it stores nothing.
  actor StubTransactionLogStorageController: TransactionLogStorageController {

    private let failure: logic_storage.StorageError

    init(failure: logic_storage.StorageError) {
      self.failure = failure
    }

    func store(_ value: TransactionLog) async throws {}
    func store(_ values: [TransactionLog]) async throws {}
    func update(_ value: TransactionLog) async throws {}

    func retrieve(_ identifier: String) async throws -> TransactionLog {
      throw failure
    }

    func retrieve(parentPresentationId: String) async throws -> [TransactionLog] {
      throw failure
    }

    func retrieveAll() async throws -> [TransactionLog] {
      throw failure
    }

    func retrieveRevision() async -> String {
      ""
    }

    func delete(_ identifier: String) async throws {}
    func deleteAll() async throws {}
  }
}
