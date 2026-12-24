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
import feature_common
import logic_core

public protocol RequestAuthorizationInteractor: Sendable {
  func loadRequestData(request: DocumentProviderRequest) async throws -> AuthorizationUIModel

  func acceptVerification(request: DocumentProviderRequest, selection: DocumentProviderSelection) async throws

  /// Records the request's history entry as not completed, then tells the system the user cancelled.
  func cancelRequest(request: DocumentProviderRequest) async
}

final actor RequestAuthorizationInteractorImpl: RequestAuthorizationInteractor {

  private let configUiLogic: ConfigUiLogic
  private let prefsController: PrefsController
  /// Set once the request's outcome is being recorded, by Accept, a decline or a cancel, so that a later Cancel cannot
  /// rewrite the history entry.
  private var isOutcomeRecorded = false

  private let walletKitController: WalletKitController

  init(
    walletKitController: WalletKitController,
    configUiLogic: ConfigUiLogic,
    prefsController: PrefsController
  ) {
    self.walletKitController = walletKitController
    self.configUiLogic = configUiLogic
    self.prefsController = prefsController
  }

  /// When the request cannot be read or is declined here, the history entry its validation wrote is recorded as not
  /// completed, with the reason.
  /// A request is declined while the user has turned off offering documents to apps and websites, since one may
  /// still arrive through a registration the system has not yet withdrawn.
  /// The request is answered with one document of each requested type the wallet holds; when the wallet holds
  /// several of a type, each combination is an option the user chooses from. An option that includes a document with a
  /// revocation record (revoked, suspended or unrecognised) is not offered, as the in-app flows refuse one, and the
  /// request is declined when none is left; when the records cannot be read, the request is declined too.
  /// The DC API library validates no reader certificate chain and returns no trust verdict, so the relying
  /// party is never reported as verified. The authority key identifier is kept for a later lookup. Without
  /// a website origin the requester gets the generic name, not the one in its unvalidated certificate, as
  /// on Android.
  func loadRequestData(request: DocumentProviderRequest) async throws -> AuthorizationUIModel {
    isOutcomeRecorded = false
    let match: DocumentProviderMatch
    let options: [[DocClaimsModel]]
    do {
      match = try await request.validate()
      options = try await offeredOptions(documents: match.documents)
    } catch {
      isOutcomeRecorded = true
      await request.completeTransaction(reasonOfNoncompletion: error.localizedDescription)
      throw error
    }
    let websiteName = request.websiteOrigin ?? LocalizableStringKey.unknownVerifier.toString
    let issuerLogoOrigins = await walletKitController.issuerLogoOrigins()

    return AuthorizationUIModel(
      issuerName: websiteName,
      options: options.map { option in
        AuthorizationUIOption(
          documents: option.compactMap {
            $0.transformToDocumentUi(isSensitive: false, issuerLogoOrigins: issuerLogoOrigins)
          }.map { document in
            AuthorizationUIDocument(
              id: document.id,
              name: document.documentName,
              requestedElements: document.documentFields
            )
          },
          selection: DocumentProviderSelection(documents: option),
          requestsUserImage: DocumentProviderPolicy.requestsUserImage(
            in: option,
            userImageClaimKeys: configUiLogic.userImageClaimKeys
          )
        )
      },
      isRelyingPartyVerified: false,
      authorityKeyIdentifier: match.authorityKeyIdentifier
    )
  }

  /// Sends only the option the user chose (`selection`), after checking those documents' records again. The request is
  /// not validated a second time, since each validation starts a new history entry; the entry written when the
  /// request was loaded is completed once the system has taken the response, or given the reason it was not.
  func acceptVerification(request: DocumentProviderRequest, selection: DocumentProviderSelection) async throws {
    isOutcomeRecorded = true
    do {
      try await checkRequest(documentIds: Array(selection.documentIds))
      try await request.sendResponse(with: selection)
      await request.completeTransaction(reasonOfNoncompletion: nil)
    } catch {
      await request.completeTransaction(reasonOfNoncompletion: error.localizedDescription)
      throw error
    }
  }

  /// After Accept, a decline or an earlier cancel the outcome is already recorded, so only the sheet is closed.
  func cancelRequest(request: DocumentProviderRequest) async {
    if !isOutcomeRecorded {
      isOutcomeRecorded = true
      await request.completeTransaction(reasonOfNoncompletion: Constants.cancelledByUser)
    }
    request.cancel()
  }

  /// The options the sheet may offer, by the setting and the revocation records (`DocumentProviderPolicy.options`);
  /// records that cannot be read decline the request.
  private func offeredOptions(documents: [DocClaimsModel]) async throws -> [[DocClaimsModel]] {
    let blocked = try await walletKitController.fetchRevokedDocumentStatuses()
    return try DocumentProviderPolicy.options(
      for: documents,
      isOffering: prefsController.getBool(forKey: .offerDocumentsToApps),
      blockedDocumentIds: Set(blocked.keys)
    )
  }

  /// Checks the setting and the revocation records again on Accept, since either may change while the sheet is open
  /// (`DocumentProviderPolicy.checkRequest`); records that cannot be read decline the request.
  private func checkRequest(documentIds: [String]) async throws {
    let blocked = try await walletKitController.fetchRevokedDocumentStatuses()
    try DocumentProviderPolicy.checkRequest(
      isOffering: prefsController.getBool(forKey: .offerDocumentsToApps),
      requestedDocumentIds: documentIds,
      blockedDocumentIds: Set(blocked.keys)
    )
  }
}

private extension RequestAuthorizationInteractorImpl {

  enum Constants {
    /// The reason recorded for a request the user closed without sharing.
    static let cancelledByUser = "Cancelled by the user"
  }
}
