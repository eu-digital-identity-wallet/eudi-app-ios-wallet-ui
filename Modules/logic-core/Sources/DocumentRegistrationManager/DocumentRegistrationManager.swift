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
import EudiWalletKit
import Foundation
import IdentityDocumentServices

public struct RegistrationDescriptor: Sendable, Equatable {

  public let documentIdentifier: String
  /// The mdoc `docType`, or the SD-JWT `vct` when `isSDJWT`.
  public let documentType: String
  public let isSDJWT: Bool
  public let invalidationDate: Date?

  public init(
    documentIdentifier: String,
    documentType: String,
    isSDJWT: Bool,
    invalidationDate: Date?
  ) {
    self.documentIdentifier = documentIdentifier
    self.documentType = documentType
    self.isSDJWT = isSDJWT
    self.invalidationDate = invalidationDate
  }
}

public protocol DocumentRegistrationManager: Sendable {
  func reconcile(desired: [RegistrationDescriptor]) async
}

@available(iOS 26.0, *)
final actor DocumentRegistrationManagerImpl: DocumentRegistrationManager {

  init() {}

  @available(iOS 26, *)
  private func makeStore() -> IdentityDocumentProviderRegistrationStore {
    IdentityDocumentProviderRegistrationStore()
  }

  /// iOS reports `notDetermined` until the app's first registration, even when "Allow on websites" is on in
  /// Settings, and that registration is what authorises the app. Waiting for `authorized` before registering meant a
  /// new install never registered, so websites found "no eligible IDs". Until then the store is touched only to
  /// register: reading its registrations while `notDetermined` did not return on the simulator.
  /// A descriptor that yields no registration, an SD-JWT below iOS 27.3 among them, contributes none here, so any
  /// registration left behind for it is withdrawn with the rest.
  func reconcile(desired: [RegistrationDescriptor]) async {

    let store = makeStore()
    let registrations = desired.compactMap { $0.registration }

    let status = await store.status
    guard Self.mayRegister(with: status) else { return }
    if status == .notDetermined {
      guard !registrations.isEmpty else { return }
      for registration in registrations {
        try? await store.addRegistration(registration)
      }
      guard await store.status == .authorized else { return }
    }
    guard let current = try? await store.registrations else { return }

    let desiredIdentifiers = Set(registrations.map { $0.documentIdentifier })
    for registration in current where !desiredIdentifiers.contains(registration.documentIdentifier) {
      try? await store.removeRegistration(
        forDocumentIdentifier: registration.documentIdentifier
      )
    }

    let registered = Dictionary(
      current.map { ($0.documentIdentifier, $0) },
      uniquingKeysWith: { first, _ in first }
    )

    for registration in registrations {
      let isWriteNeeded = Self.needsWrite(
        registration,
        registered: registered[registration.documentIdentifier]
      )
      guard isWriteNeeded else { continue }
      try? await store.addRegistration(registration)
    }
  }

  /// True unless the user turned the app off as a document provider (`notAuthorized`) or the device cannot provide
  /// documents (`notSupported`).
  static func mayRegister(with status: IdentityDocumentProviderRegistrationStore.Status) -> Bool {
    switch status {
    case .authorized, .notDetermined:
      true
    case .notAuthorized, .notSupported:
      false
    @unknown default:
      false
    }
  }

  /// The store holds one registration per identifier, so a document that changed its type, its format or its expiry
  /// is written again. A registration of a kind this build cannot read is replaced rather than kept.
  static func needsWrite(
    _ registration: any IdentityDocumentRegistration,
    registered: (any IdentityDocumentRegistration)?
  ) -> Bool {
    guard let registered else { return true }
    if let registration = registration as? MobileDocumentRegistration {
      guard let registered = registered as? MobileDocumentRegistration else { return true }
      return registered.mobileDocumentType != registration.mobileDocumentType
      || registered.invalidationDate != registration.invalidationDate
    }
    if #available(iOS 27.3, *), let registration = registration as? VerifiableCredentialRegistration {
      guard let registered = registered as? VerifiableCredentialRegistration else { return true }
      return registered.verifiableCredentialTypes != registration.verifiableCredentialTypes
      || registered.invalidationDate != registration.invalidationDate
    }
    return true
  }
}

@available(iOS 26.0, *)
extension RegistrationDescriptor {

  /// An mdoc registration is built here, for every type the wallet holds. iOS routes a request only for a type the
  /// provider entitlements declare, so the rest are never asked for, but they have been registered since this wallet
  /// first supported the Digital Credential API and withdrawing them has not been shown to be safe, so they stay.
  /// An SD-JWT goes through WalletKit's `IdentityDocument`, which holds the `vct` values it can describe to iOS and
  /// needs iOS 27.3; below that, and for any other `vct`, it describes none and nothing is registered. iOS rejects
  /// the registration while the app lacks the verifiable credential entitlement, which this repository does not
  /// declare because its extension cannot answer an SD-JWT request (see wiki/CONFIGURATION.md).
  var registration: (any IdentityDocumentRegistration)? {
    guard !isSDJWT else {
      return IdentityDocument(
        id: documentIdentifier,
        type: documentType,
        isSDJWT: true,
        validUntil: invalidationDate
      ).registration
    }
    return MobileDocumentRegistration(
      mobileDocumentType: documentType,
      supportedAuthorityKeyIdentifiers: [],
      documentIdentifier: documentIdentifier,
      invalidationDate: invalidationDate
    )
  }
}
