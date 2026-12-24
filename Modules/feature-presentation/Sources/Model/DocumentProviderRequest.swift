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
import logic_core

/// One Digital Credential API request, as the sheet of the document provider extension sees it. The extension answers
/// it with the system's request context and the DC API library, which need a newer iOS than this module.
public protocol DocumentProviderRequest: Sendable {

  /// The website that asks, or nil when the request names none.
  var websiteOrigin: String? { get }

  /// Reads the request and starts its history entry.
  func validate() async throws -> DocumentProviderMatch

  /// Sends only what `selection` holds. Returns once the system has taken the response.
  func sendResponse(with selection: DocumentProviderSelection) async throws

  /// Ends the request's history entry: as completed, or as not completed for `reasonOfNoncompletion`.
  func completeTransaction(reasonOfNoncompletion: String?) async

  /// Closes the sheet and tells the system that nothing was shared.
  func cancel()
}

/// What the wallet holds for a request.
public struct DocumentProviderMatch: Sendable {
  /// The stored documents of the requested types, each with the requested claims only.
  public let documents: [DocClaimsModel]
  /// The authority key identifier of the reader certificate's root.
  public let authorityKeyIdentifier: [UInt8]

  public init(documents: [DocClaimsModel], authorityKeyIdentifier: [UInt8]) {
    self.documents = documents
    self.authorityKeyIdentifier = authorityKeyIdentifier
  }
}
