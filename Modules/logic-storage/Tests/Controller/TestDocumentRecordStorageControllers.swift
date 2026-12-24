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
@testable import logic_storage
@testable import logic_test

/// The four stores that keep one record per document: bookmarks, revoked documents, failed renewals and failed status
/// checks.
final class TestDocumentRecordStorageControllers: EudiTest {

  private var swiftDataService: SwiftDataServiceImpl!

  override func setUp() {
    super.setUp()
    swiftDataService = SwiftDataServiceImpl(storageConfig: StubStorageConfig())
  }

  override func tearDown() {
    swiftDataService = nil
    super.tearDown()
  }

  func testBookmarkStorageController_WhenRecordsAreKept_ThenFollowsTheRulesOfAStore() async throws {
    // Then
    try await assertKeepsOneRecordPerDocument(
      in: BookmarkStorageControllerImpl(swiftDataService: swiftDataService),
      make: Bookmark.init(identifier:),
      identifier: \.identifier
    )
  }

  func testFailedReIssuedDocStorageController_WhenRecordsAreKept_ThenFollowsTheRulesOfAStore() async throws {
    // Then
    try await assertKeepsOneRecordPerDocument(
      in: FailedReIssuedDocStorageControllerImpl(swiftDataService: swiftDataService),
      make: FailedReIssuedDocument.init(identifier:),
      identifier: \.identifier
    )
  }

  func testStatusRefreshFailureStorageController_WhenRecordsAreKept_ThenFollowsTheRulesOfAStore() async throws {
    // Then
    try await assertKeepsOneRecordPerDocument(
      in: StatusRefreshFailureStorageControllerImpl(swiftDataService: swiftDataService),
      make: StatusRefreshFailure.init(identifier:),
      identifier: \.identifier
    )
  }

  func testRevokedDocumentStorageController_WhenRecordsAreKept_ThenFollowsTheRulesOfAStore() async throws {
    // Then
    try await assertKeepsOneRecordPerDocument(
      in: RevokedDocumentStorageControllerImpl(swiftDataService: swiftDataService),
      make: { RevokedDocument(identifier: $0, status: "revoked") },
      identifier: \.identifier
    )
  }

  func testRevokedDocumentStorageController_WhenTheStatusOfADocumentChanges_ThenTheNewOneIsKept() async throws {
    // Given
    let controller = RevokedDocumentStorageControllerImpl(swiftDataService: swiftDataService)
    try await controller.store(RevokedDocument(identifier: "pid", status: "suspended"))

    // When
    let first = try await controller.retrieve("pid").status
    try await controller.store(RevokedDocument(identifier: "pid", status: "revoked"))
    let second = try await controller.retrieve("pid").status
    try await controller.update(RevokedDocument(identifier: "pid"))
    let third = try await controller.retrieve("pid").status

    // Then
    XCTAssertEqual([first, second, third], ["suspended", "revoked", nil])
  }

  func testStores_WhenEachHasARecordOfTheDocument_ThenDeletingOneLeavesTheOthers() async throws {
    // Given
    let bookmarks = BookmarkStorageControllerImpl(swiftDataService: swiftDataService)
    let revoked = RevokedDocumentStorageControllerImpl(swiftDataService: swiftDataService)
    try await bookmarks.store(Bookmark(identifier: "pid"))
    try await revoked.store(RevokedDocument(identifier: "pid", status: "revoked"))

    // When
    try await bookmarks.deleteAll()

    // Then
    let left = try await revoked.retrieveAll()
    XCTAssertEqual(left.map(\.identifier), ["pid"])
  }
}

private extension TestDocumentRecordStorageControllers {

  /// Checks what every store promises: a stored record is read back, storing it again replaces it, deleting one leaves
  /// the others, and a store or a document without a record says so.
  func assertKeepsOneRecordPerDocument<Store: StorageController>(
    in store: Store,
    make: (String) -> Store.Value,
    identifier: (Store.Value) -> String
  ) async throws {
    await assertFails(with: .itemsNotFound) { _ = try await store.retrieveAll() }

    try await store.store([make("pid"), make("mdl")])
    try await store.store(make("pid"))
    try await store.update(make("mdl"))
    let stored = try await store.retrieveAll()
    XCTAssertEqual(stored.map(identifier).sorted(), ["mdl", "pid"])
    let pid = try await store.retrieve("pid")
    XCTAssertEqual(identifier(pid), "pid")

    try await store.delete("pid")
    await assertFails(with: .itemNotFound) { _ = try await store.retrieve("pid") }
    let left = try await store.retrieveAll()
    XCTAssertEqual(left.map(identifier), ["mdl"])

    try await store.deleteAll()
    await assertFails(with: .itemsNotFound) { _ = try await store.retrieveAll() }
  }

  func assertFails(with expected: StorageError, by read: () async throws -> Void) async {
    do {
      try await read()
      XCTFail("Expected \(expected)")
    } catch {
      XCTAssertEqual(error as? StorageError, expected)
    }
  }
}
