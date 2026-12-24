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

/// A store that holds nothing: it stores nothing and reads no record, and keeps whether it was cleared.
actor StubStorageController<Value: Sendable>: StorageController {

  private(set) var isCleared = false

  func store(_ value: Value) async throws {}
  func store(_ values: [Value]) async throws {}
  func update(_ value: Value) async throws {}

  func retrieve(_ identifier: String) async throws -> Value {
    throw StorageError.itemNotFound
  }

  func retrieveAll() async throws -> [Value] {
    throw StorageError.itemsNotFound
  }

  func delete(_ identifier: String) async throws {}

  func deleteAll() async throws {
    isCleared = true
  }
}

extension StubStorageController: BookmarkStorageController where Value == Bookmark {}
extension StubStorageController: RevokedDocumentStorageController where Value == RevokedDocument {}
extension StubStorageController: FailedReIssuedDocStorageController where Value == FailedReIssuedDocument {}
extension StubStorageController: StatusRefreshFailureStorageController where Value == StatusRefreshFailure {}
extension StubStorageController: DeferredIssuanceStorageController where Value == DeferredIssuance {}
