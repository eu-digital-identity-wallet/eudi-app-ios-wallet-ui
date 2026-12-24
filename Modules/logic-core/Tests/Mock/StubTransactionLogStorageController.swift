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
import logic_storage

/// An in-memory history. Can be made to fail every read, as the store ends them.
actor StubTransactionLogStorageController: TransactionLogStorageController {

  private(set) var logs: [TransactionLog] = []
  /// The identifiers `delete(_:)` was called with, in order.
  private(set) var deletedIdentifiers: [String] = []
  private(set) var isCleared = false
  private let failure: StorageError?

  init(_ logs: [TransactionLog] = [], failure: StorageError? = nil) {
    self.logs = logs
    self.failure = failure
  }

  func store(_ value: TransactionLog) async throws {
    logs.removeAll { $0.identifier == value.identifier }
    logs.append(value)
  }

  func store(_ values: [TransactionLog]) async throws {
    for value in values {
      try await store(value)
    }
  }

  func update(_ value: TransactionLog) async throws {
    try await store(value)
  }

  func retrieve(_ identifier: String) async throws -> TransactionLog {
    if let failure { throw failure }
    guard let log = logs.first(where: { $0.identifier == identifier }) else { throw StorageError.itemNotFound }
    return log
  }

  func retrieve(parentPresentationId: String) async throws -> [TransactionLog] {
    if let failure { throw failure }
    return logs.filter { $0.parentPresentationId == parentPresentationId }
  }

  func retrieveAll() async throws -> [TransactionLog] {
    if let failure { throw failure }
    guard !logs.isEmpty else { throw StorageError.itemsNotFound }
    return logs
  }

  func retrieveRevision() async -> String {
    ""
  }

  func delete(_ identifier: String) async throws {
    deletedIdentifiers.append(identifier)
    logs.removeAll { $0.identifier == identifier }
  }

  func deleteAll() async throws {
    isCleared = true
    logs = []
  }
}
