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
import SwiftData
import Foundation

protocol SwiftDataService: Actor {
  func write<T: PersistentModel & IdentifiableObject>(_ object: T) throws
  func writeAll<T: PersistentModel & IdentifiableObject>(_ objects: [T]) throws
  func read<T: PersistentModel & IdentifiableObject, R>(predicate: Predicate<T>, map: (T) -> R) throws -> R?
  func readAll<T: PersistentModel & IdentifiableObject, R>(_ type: T.Type, map: (T) -> R) throws -> [R]
  func readAll<T: PersistentModel & IdentifiableObject, R>(predicate: Predicate<T>, map: (T) -> R) throws -> [R]
  func delete<T: PersistentModel & IdentifiableObject>(predicate: Predicate<T>) throws
  func deleteAll<T: PersistentModel & IdentifiableObject>(of type: T.Type) throws
  func openStore() throws
  func replaceUnreadableStore() throws
  func eraseStore() throws
}

/// Opens the store when it is first used. While it cannot be opened every call throws, and the next one tries again.
final actor SwiftDataServiceImpl: SwiftDataService {

  private let storageConfig: StorageConfig
  private var openedContext: ModelContext?

  init(storageConfig: StorageConfig) {
    self.storageConfig = storageConfig
  }

  func write<T: PersistentModel & IdentifiableObject>(_ object: T) throws {
    let context = try getContext()
    context.insert(object)
    try context.save()
  }

  func writeAll<T: PersistentModel & IdentifiableObject>(_ objects: [T]) throws {
    let context = try getContext()
    for object in objects { context.insert(object) }
    try context.save()
  }

  func read<T: PersistentModel & IdentifiableObject, R>(predicate: Predicate<T>, map: (T) -> R) throws -> R? {
    var fd = FetchDescriptor<T>(predicate: predicate)
    fd.fetchLimit = 1
    return try getContext().fetch(fd).first.map(map)
  }

  /// Reads every object in batches of `Constants.readBatchSize`, so a large store is never materialised at once.
  func readAll<T: PersistentModel & IdentifiableObject, R>(_ type: T.Type, map: (T) -> R) throws -> [R] {
    try readAll(FetchDescriptor<T>(), map: map)
  }

  /// Reads the objects that match `predicate`, in batches as `readAll(_:map:)` does.
  func readAll<T: PersistentModel & IdentifiableObject, R>(predicate: Predicate<T>, map: (T) -> R) throws -> [R] {
    try readAll(FetchDescriptor<T>(predicate: predicate), map: map)
  }

  func delete<T: PersistentModel & IdentifiableObject>(predicate: Predicate<T>) throws {
    let context = try getContext()
    var fd = FetchDescriptor<T>(predicate: predicate)
    fd.fetchLimit = 1
    if let object = try context.fetch(fd).first {
      context.delete(object)
      try context.save()
    }
  }

  func deleteAll<T: PersistentModel & IdentifiableObject>(of type: T.Type) throws {
    let context = try getContext()
    let results = try context.fetch(FetchDescriptor<T>())
    for result in results { context.delete(result) }
    if !results.isEmpty { try context.save() }
  }
}

extension SwiftDataServiceImpl {

  /// Opens the store if it is not open yet and reads from every table, because a damaged file can open and fail only
  /// when it is read. A store that fails is closed again.
  func openStore() throws {
    do {
      try checkRecords(in: getContext())
    } catch {
      openedContext = nil
      throw error
    }
  }

  /// Deletes the files of a store that `openStore()` cannot open and opens an empty one in their place. A store that
  /// can be opened after all is kept as it is.
  func replaceUnreadableStore() throws {
    do {
      try openStore()
    } catch {
      try removeStoreFiles()
      try openStore()
    }
  }

  /// Erases the store's files, the write-ahead log included, so deleted rows cannot be read back from disk, and
  /// opens an empty store in their place, as the Android wallet rebuilds its database on reset. Works for a damaged
  /// store too.
  func eraseStore() throws {
    openedContext?.container.deleteAllData()
    openedContext = nil
    try removeStoreFiles()
    try openStore()
  }
}

private extension SwiftDataServiceImpl {

  enum Constants {
    static let readBatchSize = 100
    /// The store's file, its write-ahead log and the index of that log, as SQLite names them.
    static let storeFileSuffixes = ["", "-wal", "-shm"]
  }

  /// The context of the open store. Opens the store first if it is not open yet.
  func getContext() throws -> ModelContext {
    if let openedContext {
      return openedContext
    }
    let container = try ModelContainer(
      for: storageConfig.schemas,
      configurations: storageConfig.modelConfiguration
    )
    let context = ModelContext(container)
    openedContext = context
    return context
  }

  /// Reads all the revocation records, because they decide which documents may be shared, and one object of every
  /// other type, because the history can be long.
  func checkRecords(in context: ModelContext) throws {
    try context.enumerate(FetchDescriptor<SDRevokedDocument>(), batchSize: Constants.readBatchSize) { _ in }
    for model in storageConfig.models {
      try readFirstObject(of: model, in: context)
    }
  }

  func readFirstObject<T: PersistentModel>(of type: T.Type, in context: ModelContext) throws {
    var descriptor = FetchDescriptor<T>()
    descriptor.fetchLimit = 1
    try context.enumerate(descriptor) { _ in }
  }

  /// Deletes those of the store's files that exist. Only for a store that is not open.
  func removeStoreFiles() throws {
    let storePath = storageConfig.storeURL.path
    for suffix in Constants.storeFileSuffixes where FileManager.default.fileExists(atPath: storePath + suffix) {
      try FileManager.default.removeItem(atPath: storePath + suffix)
    }
  }

  func readAll<T: PersistentModel & IdentifiableObject, R>(
    _ descriptor: FetchDescriptor<T>,
    map: (T) -> R
  ) throws -> [R] {
    var results: [R] = []
    try getContext().enumerate(descriptor, batchSize: Constants.readBatchSize) { results.append(map($0)) }
    return results
  }
}
