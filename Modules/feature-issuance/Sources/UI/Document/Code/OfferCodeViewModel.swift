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
import logic_ui
import logic_resources
import feature_common
import logic_core
import Observation

@Copyable
struct OfferCodeViewState: ViewState {
  let isLoading: Bool
  let error: ContentErrorView.Config?
  let config: IssuanceCodeUiConfig
  let title: LocalizableStringKey
  let caption: LocalizableStringKey
  let contentHeaderConfig: ContentHeaderConfig
}

@Observable
final class OfferCodeViewModel<Router: RouterHost>: ViewModel<Router, OfferCodeViewState> {

  var isTrustBlockedAlertShowing: Bool = false

  var codeInput: String = "" {
    didSet {
      debouncedCodeInput.send(codeInput)
    }
  }
  var codeIsFocused: Bool = true

  @ObservationIgnored
  private let CODE_INPUT_DEBOUNCE = 250
  @ObservationIgnored
  private let interactor: DocumentOfferInteractor

  @ObservationIgnored
  private var issuanceTask: Task<Void, Never>?

  @ObservationIgnored
  private var debouncedCodeInput = CurrentValueSubject<String, Never>("")

  init(
    router: Router,
    interactor: DocumentOfferInteractor,
    config: any UIConfigType
  ) {
    guard
      let config = config as? IssuanceCodeUiConfig
    else {
      fatalError("OfferCodeViewModel:: Invalid configuraton")
    }
    self.interactor = interactor
    super.init(
      router: router,
      initialState: .init(
        isLoading: false,
        error: nil,
        config: config,
        title: .issuanceCodeTitle([config.issuerName]),
        caption: .issuanceCodeCaption([config.txCodeLength.string]),
        contentHeaderConfig: .init(
          appIconAndTextData: AppIconAndTextData(
            appIcon: ThemeManager.shared.image.logoEuDigitalIndentityWallet
          )
        )
      )
    )

    subscribeToCodeInput()
  }

  func checkPendingIssuance() async {

    let config: IssuanceCodeUiConfig = viewState.config

    let state = await interactor.resumeDynamicIssuance(
      issuerName: config.issuerName,
      successNavigation: config.successNavigation
    )

    switch state {
    case .success(let route):
      router.push(with: route)
    case .noPending: break
    case .issuerNotTrusted:
      setState { $0.copy(isLoading: false).copy(error: nil) }
      isTrustBlockedAlertShowing = true
    case .failure(let error):
      setState {
        $0.copy(
          isLoading: false,
          error: .init(
            description: .custom(error.errorMessage),
            cancelAction: self.setState { $0.copy(error: nil) }
          )
        )
      }
    }
  }

  func onPop() {
    switch viewState.config.navigationCancelType {
    case .popTo(let route):
      router.popTo(with: route)
    case .push(let route):
      router.push(with: route)
    case .pop:
      router.pop()
    }
  }

  func toolbarContent() -> ToolBarContent {
    .init(
      trailingActions: [],
      leadingActions: [
        .init(
          image: Theme.shared.image.chevronLeft,
          accessibilityLocator: ToolbarLocators.chevronLeft
        ) {
          self.onPop()
        }
      ]
    )
  }

  func onDisappear() {
    guard let issuanceTask else { return }
    issuanceTask.cancel()
    self.issuanceTask = nil
    setState { $0.copy(isLoading: false).copy(error: nil) }
  }

  private func onIssueDocuments() {

    guard issuanceTask == nil else { return }

    issuanceTask = Task { [weak self] in
      guard let self, !Task.isCancelled else { return }
      defer {
        if !Task.isCancelled {
          issuanceTask = nil
        }
      }

      codeIsFocused = false
      setState { $0.copy(isLoading: true).copy(error: nil) }

      let config = viewState.config
      let codeInput = self.codeInput

      let state = await interactor.issueDocuments(
        with: config.offerUri,
        issuerName: config.issuerName,
        docOffers: config.docOffers,
        successNavigation: config.successNavigation,
        txCodeValue: codeInput
      )

      guard !Task.isCancelled else {
        if case .dynamicIssuance(let session) = state {
          await session.stopPresentation()
        }
        return
      }

      switch state {
      case .success(let route):
        router.push(with: route)
      case .dynamicIssuance(let session):
        setState {
          $0.copy(
            isLoading: false
          )
        }
        router.push(
          with: .featurePresentationModule(
            .presentationRequest(
              presentationCoordinator: session.coordinator,
              originator: .featureIssuanceModule(
                .issuanceCode(config: viewState.config)
              )
            )
          )
        )
      case .issuerNotTrusted:
        setState { $0.copy(isLoading: false).copy(error: nil) }
        isTrustBlockedAlertShowing = true
      case .cancelled:
        setState { $0.copy(isLoading: false).copy(error: nil) }
      case .failure(let error):
        setState {
          $0.copy(
            isLoading: false,
            error: .init(
              description: .custom(error.errorMessage),
              cancelAction: self.resetError()
            )
          )
        }
      case .partialSuccess(let route):
        router.push(with: route)
      case .deferredSuccess(let route):
        router.push(with: route)
      }
    }
  }

  private func resetError() {
    self.setState { $0.copy(error: nil) }
    self.codeInput = ""
    self.codeIsFocused = true
  }

  private func subscribeToCodeInput() {
    debouncedCodeInput
      .dropFirst()
      .debounce(for: .milliseconds(CODE_INPUT_DEBOUNCE), scheduler: RunLoop.main)
      .removeDuplicates()
      .sink { [weak self] value in
        guard let self = self else { return }
        self.processCode(value: value)
      }.store(in: &cancellables)
  }

  private func processCode(value: String) {
    if value.count == viewState.config.txCodeLength {
      onIssueDocuments()
    }
  }
}
