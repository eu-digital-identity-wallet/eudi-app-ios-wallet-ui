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
import DcApi18013AnnexC
import IdentityDocumentServices
import IdentityDocumentServicesUI
import logic_assembly

/// The request of the system's sheet, answered through the DC API library. What the wallet offers, and when it sends or
/// records something, is decided in `RequestAuthorizationInteractor`.
struct DcApiDocumentRequest: DocumentProviderRequest {

  let context: ISO18013MobileDocumentRequestContext
  let dcApiHandler: DcApiHandler

  var websiteOrigin: String? {
    context.requestingWebsiteOrigin?.absoluteString
  }

  func validate() async throws -> DocumentProviderMatch {
    let (documents, _, authorityKeyIdentifier, _) = try await dcApiHandler.validateRequest(context.request)
    return DocumentProviderMatch(documents: documents, authorityKeyIdentifier: authorityKeyIdentifier)
  }

  func sendResponse(with selection: DocumentProviderSelection) async throws {
    try await context.sendResponse { rawRequest in

      try await dcApiHandler.validateConsistency(
        request: context.request,
        rawRequest: rawRequest
      )

      let responseData = try await dcApiHandler.buildAndEncryptResponse(
        rawRequest: rawRequest,
        originUrl: websiteOrigin,
        selectedDocumentIds: selection.documentIds,
        selectedClaimsByDocumentId: selection.claimsByDocumentId
      )

      return ISO18013MobileDocumentResponse(responseData: responseData)
    }
  }

  func completeTransaction(reasonOfNoncompletion: String?) async {
    await dcApiHandler.completeTransaction(reasonOfNoncompletion: reasonOfNoncompletion)
  }

  func cancel() {
    context.cancel()
  }
}
