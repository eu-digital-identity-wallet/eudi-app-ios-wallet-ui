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
import logic_resources
import feature_common
import logic_business
import logic_core
import logic_authentication

public protocol DocumentOfferInteractor: Sendable {
  func processOfferRequest(with uri: String) async -> OfferRequestPartialState
  func issueDocuments(
    with uri: String,
    issuerName: String,
    docOffers: [OfferedDocModel],
    successNavigation: UIConfig.TwoWayNavigationType,
    txCodeValue: String?
  ) async -> OfferResultPartialState
  func resumeDynamicIssuance(
    issuerName: String,
    successNavigation: UIConfig.TwoWayNavigationType
  ) async -> OfferDynamicIssuancePartialState
  func fetchStoredDocuments(documentIds: [String]) async -> OfferDocumentsPartialState
}

final actor DocumentOfferInteractorImpl: DocumentOfferInteractor {

  private let walletController: WalletKitController
  private let configLogic: ConfigLogic
  private let sessionController: SessionController

  init(
    walletController: WalletKitController,
    configLogic: ConfigLogic,
    sessionController: SessionController
  ) {
    self.walletController = walletController
    self.configLogic = configLogic
    self.sessionController = sessionController
  }

  func processOfferRequest(with uri: String) async -> OfferRequestPartialState {
    do {

      let codeMinLength = 4
      let codeMaxLength = 6

      let offer = try await walletController.resolveOfferUrlDocTypes(offerUri: uri)
      let hasPidStored = await !walletController.fetchIssuedDocuments(with: [.mDocPid, .sdJwtPid]).isEmpty

      if let spec = offer.txCodeSpec,
         spec.inputMode == .text || !(codeMinLength...codeMaxLength).contains(spec.length ?? 0) {
        return .failure(WalletCoreError.transactionCodeFormat(["\(codeMinLength)", "\(codeMaxLength)"]))
      }

      let hasPidInOffer = offer.docModels.first(
        where: { offer in
          let identifier = DocumentTypeIdentifier(
            rawValue: offer.docType.ifNilOrEmpty {
              offer.vct.ifNilOrEmpty {
                offer.credentialConfigurationIdentifier
              }
            }
          )
          return identifier == .mDocPid || identifier == .sdJwtPid
        }
      ) != nil

      if configLogic.forcePidActivation && !hasPidStored && !hasPidInOffer {
        return .failure(WalletCoreError.missingPid)
      }

      let issuerRegistration = await walletController.getIssuerRegistration(for: offer)
      if case .blocked(let reason) = issuerRegistration {
        return .registrationBlocked(reason)
      }

      return .success(
        offer.transformToDocumentOfferUi(
          allowedLogoOrigins: await walletController.issuerLogoOrigins().origins(ofOffer: uri)
        ),
        issuerRegistration
      )
    } catch {
      return error.isTrustBlocked ? .issuerNotTrusted : .failure(error)
    }
  }

  func issueDocuments(
    with uri: String,
    issuerName: String,
    docOffers: [OfferedDocModel],
    successNavigation: UIConfig.TwoWayNavigationType,
    txCodeValue: String?
  ) async -> OfferResultPartialState {
    do {

      let issuance = try await sessionController.duringExternalFlow {
        try Task.checkCancellation()
        return try await walletController.issueDocumentsByOfferUrl(
          offerUri: uri,
          docTypes: docOffers,
          txCodeValue: txCodeValue
        )
      }
      let issuedDocuments = issuance.documents

      if !issuance.issuerRegistration.vouchesForIssuer {
        await discard(issuedDocuments)
        return .issuerNotTrusted
      }

      if issuedDocuments.isEmpty {
        return .failure(WalletCoreError.unableToIssueAndStore)
      } else if issuedDocuments.first(where: { $0.isDeferred }) != nil {
        return .deferredSuccess(
          retrieveDeferredRoute(
            caption: .issuanceSuccessDeferredCaption([issuerName]),
            successNavigation: successNavigation,
            title: .init(
              value: .inProgress,
              color: Theme.shared.color.pending
            ),
            buttonTitle: .okButton,
            visualKind: .customIcon(
              Theme.shared.image.documentSuccessPending,
              Color.clear
            )
          )
        )
      } else if let authorizePresentationUrl = issuedDocuments.first?.authorizePresentationUrl {
        guard
          let presentationUrl = authorizePresentationUrl.toCompatibleUrl(),
          let presentationComponents = URLComponents(url: presentationUrl, resolvingAgainstBaseURL: true) else {
          return .failure(WalletCoreError.unableToIssueAndStore)
        }
        try Task.checkCancellation()
        let coordinator = await walletController.startSameDevicePresentation(deepLink: presentationComponents)
        let session = DynamicIssuanceSession(coordinator: coordinator, walletController: walletController)
        guard !Task.isCancelled else {
          await session.stopPresentation()
          return .cancelled
        }
        return .dynamicIssuance(session)
      } else if issuedDocuments.count == docOffers.count {
        let documentIdentifiers = issuedDocuments.compactMap { $0.id }
        return await fetchAndHandleDocuments(
          successNavigation: successNavigation,
          documentIdentifiers: documentIdentifiers
        )
      } else {

        let documentIdentifiers = issuedDocuments.compactMap { $0.id }
        return await fetchAndHandleDocuments(
          successNavigation: successNavigation,
          documentIdentifiers: documentIdentifiers,
          isPartialState: true,
          notIssuedDocumentNames: Self.notIssuedDocumentNames(
            offered: docOffers,
            issuedDocTypes: issuedDocuments.map(\.docType)
          )
        )
      }

    } catch is CancellationError {
      return .cancelled
    } catch {
      return error.isTrustBlocked ? .issuerNotTrusted : .failure(error)
    }
  }

  func resumeDynamicIssuance(
    issuerName: String,
    successNavigation: UIConfig.TwoWayNavigationType
  ) async -> OfferDynamicIssuancePartialState {

    guard let pendingData = await walletController.getDynamicIssuancePendingData() else {
      return .noPending
    }

    do {
      let doc = try await walletController.resumePendingIssuance(
        pendingDoc: pendingData.pendingDoc,
        webUrl: pendingData.url
      )

      if doc.status == .issued {
        let state = await self.fetchStoredDocuments(documentIds: [doc.id])
        switch state {
        case .success(let documents):
            return .success(
              retrieveDocumentSuccessRoute(
                successNavigation: successNavigation,
                documents: documents
              )
            )
        case .failure:
          return .failure(WalletCoreError.unableToIssueAndStore)
        }
      } else if doc.status == .deferred {
        return .success(
          retrieveDeferredRoute(
            caption: .issuanceSuccessDeferredCaption([issuerName]),
            successNavigation: successNavigation,
            title: .init(
              value: .inProgress,
              color: Theme.shared.color.pending
            ),
            buttonTitle: .okButton,
            visualKind: .customIcon(
              Theme.shared.image.documentSuccessPending,
              Color.clear
            )
          )
        )
      } else {
        return .failure(WalletCoreError.unableToIssueAndStore)
      }

    } catch {
      return error.isTrustBlocked ? .issuerNotTrusted : .failure(error)
    }
  }

  func fetchStoredDocuments(documentIds: [String]) async -> OfferDocumentsPartialState {
    let documents = await walletController.fetchDocuments(with: documentIds)
    let issuerLogoOrigins = await walletController.issuerLogoOrigins()
    let documentsDetails = documents.compactMap {
      $0.transformToDocumentUi(isSensitive: false, issuerLogoOrigins: issuerLogoOrigins)
    }

    if documentsDetails.isEmpty {
      return .failure(WalletCoreError.unableFetchDocument)
    }
    return .success(documentsDetails)
  }

  /// The names of the offered documents that were not issued: each issued document accounts for one offered
  /// document of its type.
  static func notIssuedDocumentNames(offered: [OfferedDocModel], issuedDocTypes: [String]) -> [String] {
    var remaining = issuedDocTypes
    return offered.compactMap { offer in
      if let index = remaining.firstIndex(where: { $0 == offer.docTypeOrVct }) {
        remaining.remove(at: index)
        return nil
      }
      return offer.displayName
    }
  }

  private func discard(_ documents: [WalletStorage.Document]) async {
    for document in documents {
      try? await walletController.deleteDocument(with: document.id, status: document.status)
    }
  }

  private func fetchAndHandleDocuments(
    successNavigation: UIConfig.TwoWayNavigationType,
    documentIdentifiers: [String],
    isPartialState: Bool = false,
    notIssuedDocumentNames: [String] = []
  ) async -> OfferResultPartialState {
    let state = await self.fetchStoredDocuments(documentIds: documentIdentifiers)
    switch state {
    case .success(let documents):
        if isPartialState {
          return .partialSuccess(
            retrieveDocumentSuccessRoute(
              successNavigation: successNavigation,
              documents: documents,
              notIssuedDocumentNames: notIssuedDocumentNames
            )
          )
        } else {
          return .success(
            retrieveDocumentSuccessRoute(
              successNavigation: successNavigation,
              documents: documents
            )
          )
        }
    case .failure:
      return .failure(WalletCoreError.unableToIssueAndStore)
    }
  }

  private func retrieveDeferredRoute(
    caption: LocalizableStringKey,
    successNavigation: UIConfig.TwoWayNavigationType,
    title: UIConfig.Success.Title,
    buttonTitle: LocalizableStringKey,
    visualKind: UIConfig.Success.VisualKind
  ) -> AppRoute {
    var navigationType: UIConfig.DeepLinkNavigationType {
      return switch successNavigation {
      case .popTo(let route): .pop(screen: route)
      case .push(let route): .push(screen: route)
      }
    }

    return .featureCommonModule(
      .genericSuccess(
        config: UIConfig.Success(
          title: title,
          subtitle: caption,
          buttons: [
            .init(
              title: buttonTitle,
              style: .primary,
              navigationType: navigationType
            )
          ],
          visualKind: visualKind
        )
      )
    )
  }

  private func retrieveDocumentSuccessRoute(
    successNavigation: UIConfig.TwoWayNavigationType,
    documents: [DocumentUIModel],
    notIssuedDocumentNames: [String] = []
  ) -> AppRoute {
    var navigationType: UIConfig.DeepLinkNavigationType {
      return switch successNavigation {
      case .popTo(let route): .pop(screen: route)
      case .push(let route): .push(screen: route)
      }
    }

    return .featureIssuanceModule(
      .issuanceSuccess(
        config: DocumentSuccessUIConfig(
          successNavigation: navigationType,
          relyingParty: documents.first?.issuer?.name,
          issuerLogoUrl: documents.first?.issuer?.logoUrl,
          relyingPartyIsTrusted: false,
          isIssuingDocument: true,
          notIssuedDocumentNames: notIssuedDocumentNames
        ),
        requestItems: documents.map { item in
          ListItemSection(
            id: item.id,
            title: item.documentName,
            listItems: item.documentFields
          )
        }
      )
    )
  }
}

public enum OfferRequestPartialState: Sendable {
  case success(DocumentOfferUIModel, IssuerRegistration?)
  case registrationBlocked(IssuerRegistration.BlockedReason)
  case issuerNotTrusted
  case failure(Error)
}

public enum OfferResultPartialState: Sendable {
  case success(AppRoute)
  case partialSuccess(AppRoute)
  case deferredSuccess(AppRoute)
  case dynamicIssuance(DynamicIssuanceSession)
  case issuerNotTrusted
  case cancelled
  case failure(Error)
}

public enum OfferDynamicIssuancePartialState: Sendable {
  case success(AppRoute)
  case issuerNotTrusted
  case noPending
  case failure(Error)
}

public enum OfferDocumentsPartialState: Sendable {
  case success([DocumentUIModel])
  case failure(Error)
}
