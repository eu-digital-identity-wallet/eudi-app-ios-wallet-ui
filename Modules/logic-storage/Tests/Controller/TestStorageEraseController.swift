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
import SQLite3
@testable import logic_storage
@testable import logic_test

final class TestStorageEraseController: EudiTest {

  private var folder: URL!
  private var config: StubStorageConfig!
  private var bookmarks: BookmarkStorageControllerImpl!
  private var controller: StorageEraseControllerImpl!

  override func setUpWithError() throws {
    folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    config = StubStorageConfig(folder: folder)
    let service = SwiftDataServiceImpl(storageConfig: config)
    bookmarks = BookmarkStorageControllerImpl(swiftDataService: service)
    controller = StorageEraseControllerImpl(swiftDataService: service)
  }

  override func tearDownWithError() throws {
    bookmarks = nil
    controller = nil
    config = nil
    try FileManager.default.removeItem(at: folder)
    folder = nil
  }

  func testOpenStore_WhenTheFileIsDamaged_ThenThrowsAndKeepsTheFile() async throws {
    // Given
    try damageStore()

    // When
    do {
      try await controller.openStore()
      XCTFail("Expected the store not to open")
    } catch {}

    // Then
    XCTAssertEqual(try Data(contentsOf: config.storeURL), Self.damagedContent)
  }

  func testStore_WhenTheStoreCannotBeOpened_ThenThrowsAndWorksOnceItCan() async throws {
    // Given
    try damageStore()

    // When
    do {
      try await bookmarks.store(Bookmark(identifier: "a"))
      XCTFail("Expected the write to fail")
    } catch {}
    try FileManager.default.removeItem(at: config.storeURL)
    try await bookmarks.store(Bookmark(identifier: "b"))

    // Then
    let stored = try await bookmarks.retrieveAll().map(\.identifier)
    XCTAssertEqual(stored, ["b"])
  }

  func testReplaceUnreadableStore_WhenTheFileIsDamaged_ThenOpensAnEmptyStore() async throws {
    // Given
    try damageStore()

    // When
    try await controller.replaceUnreadableStore()
    try await bookmarks.store(Bookmark(identifier: "a"))

    // Then
    let stored = try await bookmarks.retrieveAll().map(\.identifier)
    XCTAssertEqual(stored, ["a"])
  }

  func testReplaceUnreadableStore_WhenTheStoreOpens_ThenKeepsItsRecords() async throws {
    // Given
    try await bookmarks.store(Bookmark(identifier: "a"))
    let restarted = SwiftDataServiceImpl(storageConfig: config)

    // When
    try await StorageEraseControllerImpl(swiftDataService: restarted).replaceUnreadableStore()

    // Then
    let stored = try await BookmarkStorageControllerImpl(swiftDataService: restarted).retrieveAll().map(\.identifier)
    XCTAssertEqual(stored, ["a"])
  }

  func testReplaceUnreadableStore_WhenTheFilesCannotBeDeleted_ThenThrowsAndAsksAgainNextTime() async throws {
    // Given
    try damageStore()
    try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }

    // When
    do {
      try await controller.replaceUnreadableStore()
      XCTFail("Expected the store not to be replaced")
    } catch {}

    // Then
    do {
      try await controller.openStore()
      XCTFail("Expected the store not to open")
    } catch {}
  }

  func testOpenStore_WhenOneTableIsDamaged_ThenThrowsAndTheStoreCanBeReplaced() async throws {
    for table in Self.tables {
      // Given
      let restarted = try await makeStoreWithDamage(in: table).controller

      // When
      do {
        try await restarted.openStore()
        XCTFail("Expected \(table) not to be read")
      } catch {}
      try await restarted.replaceUnreadableStore()

      // Then
      try await restarted.openStore()
    }
  }

  func testReplaceUnreadableStore_WhenOneTableIsDamaged_ThenNewRecordsSurviveARestart() async throws {
    for table in Self.tables {
      // Given
      let damaged = try await makeStoreWithDamage(in: table)

      // When
      try await damaged.controller.replaceUnreadableStore()
      try await BookmarkStorageControllerImpl(swiftDataService: damaged.service).store(Bookmark(identifier: "a"))

      // Then
      let restarted = SwiftDataServiceImpl(storageConfig: damaged.config)
      let stored = try await BookmarkStorageControllerImpl(swiftDataService: restarted).retrieveAll().map(\.identifier)
      XCTAssertEqual(stored, ["a"])
    }
  }

  func testOpenStore_WhenTheIntactFileIsPutBack_ThenOpensIt() async throws {
    // Given
    let damaged = try await makeStoreWithDamage(in: "ZSDBOOKMARK")

    // When
    do {
      try await damaged.controller.openStore()
      XCTFail("Expected the damaged store not to be read")
    } catch {}
    try FileManager.default.removeItem(at: damaged.config.storeURL)
    try damaged.intactFile.write(to: damaged.config.storeURL)

    // Then
    try await damaged.controller.openStore()
  }

  func testEraseStore_WhenOneTableIsDamaged_ThenOpensAnEmptyStore() async throws {
    for table in Self.tables {
      // Given
      let restarted = try await makeStoreWithDamage(in: table).controller

      // When
      try await restarted.eraseStore()

      // Then
      try await restarted.openStore()
    }
  }
}

private extension TestStorageEraseController {

  static let damagedContent = Data(repeating: 0x41, count: 8_192)
  static let tables = ["ZSDREVOKEDDOCUMENT", "ZSDTRANSACTIONLOG", "ZSDBOOKMARK"]

  struct DatabaseError: Error {}

  /// A damaged store, its file from before the damage, and a service that has not opened it yet.
  struct DamagedStore {
    let config: StubStorageConfig
    let intactFile: Data
    let service: SwiftDataServiceImpl
    let controller: StorageEraseControllerImpl
  }

  /// A store that opens, with the first page of `table` overwritten.
  func makeStoreWithDamage(in table: String) async throws -> DamagedStore {
    let storeConfig = StubStorageConfig(folder: folder.appendingPathComponent(UUID().uuidString))
    try FileManager.default.createDirectory(at: try XCTUnwrap(storeConfig.folder), withIntermediateDirectories: true)
    try await StorageEraseControllerImpl(
      swiftDataService: SwiftDataServiceImpl(storageConfig: storeConfig)
    ).openStore()
    let service = SwiftDataServiceImpl(storageConfig: storeConfig)
    return DamagedStore(
      config: storeConfig,
      intactFile: try overwriteFirstPage(of: table, at: storeConfig.storeURL),
      service: service,
      controller: StorageEraseControllerImpl(swiftDataService: service)
    )
  }

  /// Returns the file as it was before.
  func overwriteFirstPage(of table: String, at url: URL) throws -> Data {
    var database: OpaquePointer?
    defer { sqlite3_close(database) }
    guard
      sqlite3_open(url.path, &database) == SQLITE_OK,
      sqlite3_exec(database, "PRAGMA wal_checkpoint(TRUNCATE)", nil, nil, nil) == SQLITE_OK
    else {
      throw DatabaseError()
    }
    let page = try readNumber("SELECT rootpage FROM sqlite_master WHERE name = '\(table)'", from: database)
    let pageSize = try readNumber("PRAGMA page_size", from: database)
    let intactFile = try Data(contentsOf: url)
    let file = try FileHandle(forWritingTo: url)
    defer { try? file.close() }
    try file.seek(toOffset: UInt64((page - 1) * pageSize))
    try file.write(contentsOf: Data(repeating: 0x41, count: pageSize))
    return intactFile
  }

  func readNumber(_ query: String, from database: OpaquePointer?) throws -> Int {
    var statement: OpaquePointer?
    defer { sqlite3_finalize(statement) }
    guard
      sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK,
      sqlite3_step(statement) == SQLITE_ROW
    else {
      throw DatabaseError()
    }
    return Int(sqlite3_column_int64(statement, 0))
  }

  /// Puts content that is no database in the store's file, its write-ahead log and the index of that log.
  func damageStore() throws {
    for suffix in ["", "-wal", "-shm"] {
      try Self.damagedContent.write(to: URL(fileURLWithPath: config.storeURL.path + suffix))
    }
  }
}
