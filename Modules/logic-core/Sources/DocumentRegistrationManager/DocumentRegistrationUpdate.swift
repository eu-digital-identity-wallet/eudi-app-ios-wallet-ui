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

/// Checks the shared wallet state again after updating the system registry.
enum DocumentRegistrationUpdate {

  /// Off or unreadable revocation records mean an empty desired set. If documents cannot be read, withdraw only
  /// when there are known revocations, since we cannot establish which documents are eligible.
  static func snapshot(
    isOffering: Bool,
    blockedDocumentIds: @Sendable () async throws -> Set<String>,
    candidates: @Sendable () async throws -> [RegistrationDescriptor]
  ) async -> [RegistrationDescriptor]? {
    guard isOffering, let blocked = try? await blockedDocumentIds() else { return [] }
    guard let candidates = try? await candidates() else { return blocked.isEmpty ? nil : [] }
    return candidates
      .filter { !blocked.contains($0.documentIdentifier) }
      .sorted { $0.documentIdentifier < $1.documentIdentifier }
  }

  /// The app and its extension each reconcile the system registry. If shared wallet state changes while a pass
  /// is writing, repeat with the current snapshot before returning.
  static func reconcile(
    snapshot: @Sendable () async -> [RegistrationDescriptor]?,
    apply: @Sendable ([RegistrationDescriptor]) async -> Void
  ) async {
    guard var desired = await snapshot() else { return }
    while !Task.isCancelled {
      await apply(desired)
      guard let latest = await snapshot(), latest != desired else { return }
      desired = latest
    }
  }
}
