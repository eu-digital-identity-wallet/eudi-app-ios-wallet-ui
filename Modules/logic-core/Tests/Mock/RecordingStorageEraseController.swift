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

/// Records what is asked of the store. Can be made to fail every call, as a store that cannot be opened or erased.
actor RecordingStorageEraseController: StorageEraseController {

  enum Call {
    case open
    case replaceUnreadable
    case erase
  }

  struct StoreFailure: Error {}

  private(set) var calls: [Call] = []
  private let fails: Bool

  init(fails: Bool = false) {
    self.fails = fails
  }

  func openStore() async throws {
    try record(.open)
  }

  func replaceUnreadableStore() async throws {
    try record(.replaceUnreadable)
  }

  func eraseStore() async throws {
    try record(.erase)
  }

  private func record(_ call: Call) throws {
    calls.append(call)
    guard !fails else { throw StoreFailure() }
  }
}
