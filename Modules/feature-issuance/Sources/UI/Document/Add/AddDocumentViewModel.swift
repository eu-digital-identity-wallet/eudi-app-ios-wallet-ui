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
import feature_common
import logic_core
import OrderedCollections
import Observation

@Copyable
struct AddDocumentViewState: ViewState {
  let addDocumentCellModels: OrderedDictionary<String, [AddDocumentUIModel]>
  let error: ContentErrorView.Config?
  let config: IssuanceFlowUiConfig

  var isFlowCancellable: Bool {
    return config.isExtraDocumentFlow
  }

  var isLoading: Bool {
    guard !addDocumentCellModels.isEmpty else { return false }
    return addDocumentCellModels
      .flatMap { $0.value }
      .allSatisfy { $0.isLoading }
  }
}

@Observable
final class AddDocumentViewModel<Router: RouterHost>: ViewModel<Router, AddDocumentViewState> {

  var isTrustBlockedAlertShowing: Bool = false
  var isRegistrationBlockedAlertShowing: Bool = false

  private let interactor: AddDocumentInteractor
  private let deepLinkController: DeepLinkController
  @ObservationIgnored private var issuanceTask: Task<Void, Never>?

  init(
    router: Router,
    interactor: AddDocumentInteractor,
    deepLinkController: DeepLinkController,
    config: any UIConfigType
  ) {
    guard let config = config as? IssuanceFlowUiConfig else {
      fatalError("AddDocumentViewModel:: Invalid configuraton")
    }
    self.interactor = interactor
    self.deepLinkController = deepLinkController
    super.init(
      router: router,
      initialState: .init(
        addDocumentCellModels: AddDocumentUIModel.mocks,
        error: nil,
        config: config
      )
    )
  }

  func initialize() async {

    setState {
      $0
        .copy(
          addDocumentCellModels: viewState.addDocumentCellModels.isEmpty
          ? AddDocumentUIModel.mocks
          : viewState.addDocumentCellModels
        )
        .copy(error: nil)
    }

    let link = hasDeepLink()

    switch await self.interactor.fetchScopedDocuments(
      with: viewState.config.flow
    ) {
    case .success(let documents):
      setState {
        $0.copy(
          addDocumentCellModels: documents
        )
        .copy(error: nil)
      }
    case .issuerNotTrusted:
      setState {
        $0.copy(
          addDocumentCellModels: [:]
        )
        .copy(error: nil)
      }
      isTrustBlockedAlertShowing = true
    case .failure(let error):
      setState {
        $0.copy(
          addDocumentCellModels: [:],
          error: link == nil
          ? .init(
            description: .custom(error.errorMessage),
            cancelAction: self.setState { $0.copy(error: nil) },
            action: { Task { await self.initialize() } }
          )
          : nil
        )
      }
    }
    if let link {
      handleDeepLink(with: link)
    } else {
      await handleResumeIssuance()
    }
  }

  func onClick(
    issuerId: String,
    configIds: [String],
    docTypeIdentifier: DocumentTypeIdentifier
  ) {
    issueDocument(
      issuerId: issuerId,
      configIds: configIds,
      docTypeIdentifier: docTypeIdentifier
    )
  }

  func onScanClick() {
    var successNavigation: UIConfig.TwoWayNavigationType {
      switch viewState.config.flow {
      case .noDocument:
        .push(.featureDashboardModule(.dashboard))
      case .extraDocument:
        .popTo(.featureDashboardModule(.dashboard))
      }
    }

    router.push(
      with: .featureCommonModule(
        .qrScanner(
          config: ScannerUiConfig(
            flow: .issuing(
              successNavigation: successNavigation,
              cancelNavigation: .popTo(
                .featureIssuanceModule(
                  .issuanceAddDocument(config: viewState.config)
                )
              )
            )
          )
        )
      )
    )
  }

  func pop() {
    router.pop()
  }

  func onDisappear() {
    guard let issuanceTask else { return }
    issuanceTask.cancel()
    self.issuanceTask = nil
    setState {
      $0.copy(addDocumentCellModels: transformCellLoadingState(with: false)).copy(error: nil)
    }
  }

  func onTrustBlockedClose() {
    isTrustBlockedAlertShowing = false
    if case .extraDocument = viewState.config.flow {
      pop()
    }
  }

  func toolbarContent() -> ToolBarContent? {
    let scanAction = scanToolbarAction()
    return switch viewState.config.flow {
    case .noDocument:
      .init(trailingActions: [scanAction])
    case .extraDocument:
      .init(
        trailingActions: [scanAction],
        leadingActions: [
          .init(
            image: Theme.shared.image.chevronLeft,
            accessibilityLocator: ToolbarLocators.chevronLeft
          ) {
            self.pop()
          }
        ]
      )
    }
  }

  private func scanToolbarAction() -> ToolBarContent.Action {
    .init(
      image: Theme.shared.image.qrCodeViewfinder,
      accessibilityLocator: AddDocumentLocators.scanQrCode,
      accessibilityLabel: .scanQrCode
    ) {
      self.onScanClick()
    }
  }

  private func handleResumeIssuance() async {

    setState {
      $0.copy(
        addDocumentCellModels: transformCellLoadingState(with: true)
      )
    }

    let state = await interactor.resumeDynamicIssuance()

    switch state {
    case .success(let docId):
      await fetchStoredDocuments(docIds: [docId])
    case .deferredSuccess:
      router.push(
        with: onDeferredSuccess()
      )
    case .noPending:
      setState {
        $0.copy(
          addDocumentCellModels: transformCellLoadingState(with: false)
        )
      }
    case .issuerNotTrusted:
      setState {
        $0.copy(
          addDocumentCellModels: transformCellLoadingState(with: false)
        )
        .copy(error: nil)
      }
      isTrustBlockedAlertShowing = true
    case .failure(let error):
      setState {
        $0.copy(
          addDocumentCellModels: transformCellLoadingState(with: false),
          error: .init(
            description: .custom(error.errorMessage),
            cancelAction: self.setState { $0.copy(error: nil) }
          )
        )
      }
    }
  }

  private func issueDocument(
    issuerId: String,
    configIds: [String],
    docTypeIdentifier: DocumentTypeIdentifier
  ) {
    guard issuanceTask == nil else { return }
    issuanceTask = Task { [weak self] in
      guard let self, !Task.isCancelled else { return }
      defer {
        if !Task.isCancelled {
          issuanceTask = nil
        }
      }

      setState {
        $0.copy(
          addDocumentCellModels: transformCellLoadingState(with: true)
        )
        .copy(error: nil)
      }

      let state = await interactor.issueDocument(
        issuerId: issuerId,
        configIds: configIds,
        docTypeIdentifier: docTypeIdentifier
      )

      guard !Task.isCancelled else {
        if case .dynamicIssuance(let session) = state {
          await session.stopPresentation()
        }
        return
      }

      switch state {
      case .success(let docIds, let notIssuedDocumentNames):
        await fetchStoredDocuments(docIds: docIds, notIssuedDocumentNames: notIssuedDocumentNames)
      case .dynamicIssuance(let session):
        setState {
          $0.copy(
            addDocumentCellModels: transformCellLoadingState(with: false)
          )
        }
        router.push(
          with: .featurePresentationModule(
            .presentationRequest(
              presentationCoordinator: session.coordinator,
              originator: .featureIssuanceModule(.issuanceAddDocument(config: viewState.config))
            )
          )
        )
      case .issuerNotTrusted:
        setState {
          $0.copy(
            addDocumentCellModels: transformCellLoadingState(with: false)
          )
          .copy(error: nil)
        }
        isTrustBlockedAlertShowing = true
      case .registrationBlocked:
        setState {
          $0.copy(
            addDocumentCellModels: transformCellLoadingState(with: false)
          )
          .copy(error: nil)
        }
        isRegistrationBlockedAlertShowing = true
      case .cancelled:
        setState {
          $0.copy(addDocumentCellModels: transformCellLoadingState(with: false)).copy(error: nil)
        }
      case .failure(let error):
        setState {
          $0.copy(
            addDocumentCellModels: transformCellLoadingState(with: false),
            error: .init(
              description: .custom(error.errorMessage),
              cancelAction: self.setState { $0.copy(error: nil) }
            )
          )
        }
      case .deferredSuccess(let scopedDocument):
        router.push(
          with: onDeferredSuccess(
            issuerName: scopedDocument.issuer,
            documentName: scopedDocument.name
          )
        )
      }
    }
  }

  private func onDeferredSuccess(
    issuerName: String = "",
    documentName: String = ""
  ) -> AppRoute {
    var navigationType: UIConfig.DeepLinkNavigationType {
      return switch viewState.config.flow {
      case .noDocument:
          .push(screen: .featureDashboardModule(.dashboard))
      case .extraDocument:
          .pop(screen: .featureDashboardModule(.dashboard))
      }
    }

    var subTitle: LocalizableStringKey {
      if documentName.isEmpty {
        return .scopedIssuanceSuccessDeferredCaption
      } else if issuerName.isEmpty {
        return .scopedIssuanceSuccessDeferredCaptionDocName([documentName])
      } else {
        return .scopedIssuanceSuccessDeferredCaptionDocNameAndIssuer([documentName, issuerName])
      }
    }

    return .featureCommonModule(
      .genericSuccess(
        config: UIConfig.Success(
          title: .init(
            value: .inProgress,
            color: Theme.shared.color.pending
          ),
          subtitle: subTitle,
          buttons: [
            .init(
              title: .okButton,
              style: .primary,
              navigationType: navigationType
            )
          ],
          visualKind: .customIcon(
            Theme.shared.image.documentSuccessPending,
            Color.clear
          )
        )
      )
    )
  }

  private func transformCellLoadingState(with isLoading: Bool) -> OrderedDictionary<String, [AddDocumentUIModel]> {
    viewState.addDocumentCellModels.mapValues { models in
      models.map { model in
        var updated = model
        updated.isLoading = isLoading
        return updated
      }
    }
  }

  private func hasDeepLink() -> String? {
    guard let deepLink = deepLinkController.getPendingDeepLinkAction(), deepLink.action == .credential_offer else {
      return nil
    }
    deepLinkController.removeCachedDeepLinkURL()
    return deepLink.plainUrl.absoluteString
  }

  private func handleDeepLink(with uri: String) {
    router.push(
      with: .featureIssuanceModule(
        .credentialOfferRequest(
          config: UIConfig.Generic(
            arguments: ["uri": uri],
            navigationSuccessType: .push(.featureDashboardModule(.dashboard)),
            navigationCancelType: .pop
          )
        )
      )
    )
  }

  private func fetchStoredDocuments(docIds: [String], notIssuedDocumentNames: [String] = []) async {

    let state = await interactor.fetchStoredDocuments(documentIds: docIds)
    guard !Task.isCancelled else { return }

    let onSuccesNavigation = switch viewState.config.flow {
    case .noDocument:
      UIConfig.DeepLinkNavigationType.push(screen: .featureDashboardModule(.dashboard))
    case .extraDocument:
      UIConfig.DeepLinkNavigationType.pop(screen: .featureDashboardModule(.dashboard))
    }

    switch state {
    case .success(let documents):
      router.push(
        with: .featureIssuanceModule(
          .issuanceSuccess(
            config: DocumentSuccessUIConfig(
              successNavigation: onSuccesNavigation,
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
      )
    case .failure(let error):
      setState {
        $0.copy(
          addDocumentCellModels: transformCellLoadingState(with: false),
          error: .init(
            description: .custom(error.errorMessage),
            cancelAction: self.setState { $0.copy(error: nil) }
          )
        )
      }
    }
  }
}
