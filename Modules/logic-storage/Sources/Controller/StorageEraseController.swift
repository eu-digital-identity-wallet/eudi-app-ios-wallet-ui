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
import Foundation

/// Works on the SwiftData store as a whole: opens it at start-up, replaces it when it cannot be opened, and erases it
/// for the factory reset, after its records were deleted one store at a time.
public protocol StorageEraseController: Sendable {
  /// Opens the store if it is not open yet, and throws when that is not possible or its records cannot be read.
  func openStore() async throws
  /// Replaces a store that cannot be opened with an empty one; a store that opens after all keeps its records.
  func replaceUnreadableStore() async throws
  func eraseStore() async throws
}

/// The `StorageEraseController` of the app, on `SwiftDataService`.
final actor StorageEraseControllerImpl: StorageEraseController {

  private let swiftDataService: SwiftDataService

  init(swiftDataService: SwiftDataService) {
    self.swiftDataService = swiftDataService
  }

  func openStore() async throws {
    try await swiftDataService.openStore()
  }

  func replaceUnreadableStore() async throws {
    try await swiftDataService.replaceUnreadableStore()
  }

  func eraseStore() async throws {
    try await swiftDataService.eraseStore()
  }
}
