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
import logic_ui
import logic_resources
import logic_core

public struct AuthorizationUIModel: Sendable {
  let issuerName: String
  /// The ways to answer the request, one document of each requested type the wallet holds in each; the user chooses
  /// one when there are several (`DocumentProviderPolicy.options`).
  let options: [AuthorizationUIOption]
  /// Whether the relying party was found trusted. Only a real trust verdict may set it.
  let isRelyingPartyVerified: Bool
  /// The authority key identifier of the reader certificate's root, kept for a trust-list lookup.
  let authorityKeyIdentifier: [UInt8]
}

/// One way to answer the request: the documents the sheet shows for it, and what the response may then contain.
struct AuthorizationUIOption: Sendable {
  let documents: [AuthorizationUIDocument]
  let selection: DocumentProviderSelection
  /// Whether the claims requested from these documents include a picture of the holder
  /// (`DocumentProviderPolicy.requestsUserImage(in:userImageClaimKeys:)`).
  let requestsUserImage: Bool
}

struct AuthorizationUIDocument: Sendable, Identifiable {
  let id: String
  let name: String
  let requestedElements: [GenericExpandableItem]

  init(
    id: String = UUID().uuidString,
    name: String,
    requestedElements: [GenericExpandableItem] = []
  ) {
    self.id = id
    self.name = name
    self.requestedElements = requestedElements
  }
}

public struct AuthorizationUIRequestItem: Sendable, Identifiable {
  public let id: String
  public let section: GenericListItemSection

  init(
    id: String = UUID().uuidString,
    section: GenericListItemSection
  ) {
    self.id = id
    self.section = section
  }
}

extension Array where Element == AuthorizationUIDocument {
  func toRequestItems() -> [AuthorizationUIRequestItem] {
    self.map { document in
      return AuthorizationUIRequestItem(
        id: document.id,
        section: .init(
          id: document.id,
          title: document.name,
          listItems: document.requestedElements
        )
      )
    }
  }
}
