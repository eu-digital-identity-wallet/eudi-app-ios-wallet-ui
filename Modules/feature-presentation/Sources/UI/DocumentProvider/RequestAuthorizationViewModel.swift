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
import feature_common
import logic_core
import Observation

@Copyable
public struct RequestAuthorizationViewState: ViewState {
  /// The documents of each way to answer the request; the sheet offers them as options when there are several.
  public let options: [[AuthorizationUIRequestItem]]
  /// The option Accept sends; the first until the user selects another.
  public let selectedOptionIndex: Int
  public let errorMessage: String?
  public let isLoading: Bool
  public let contentHeaderConfig: ContentHeaderConfig
  /// The warning to acknowledge before Accept: `accessCertificateNotTrusted` while the requester is not
  /// verified, which the reference app never reports it to be.
  public let warning: RegistrationWarning?
  /// Shows the biometric-data notice, and Accept asks for confirmation first, as Share does in the app, when the
  /// selected option includes a picture of the holder.
  public let requestsUserImage: Bool
}

@MainActor
@Observable
public final class RequestAuthorizationViewModel: DocumentProviderViewModel<RequestAuthorizationViewState> {
  public var showBiometryView: Bool = false
  public var isRiskAcknowledged: Bool = false
  public var isUserImageConfirmationShowing: Bool = false

  private var isRequestAuthorized: Bool = false
  private var options: [AuthorizationUIOption] = []

  private let request: DocumentProviderRequest
  private let interactor: RequestAuthorizationInteractor

  public init(request: DocumentProviderRequest, interactor: RequestAuthorizationInteractor) {
    self.request = request
    self.interactor = interactor
    super.init(
      initialState: .init(
        options: [],
        selectedOptionIndex: 0,
        errorMessage: nil,
        isLoading: true,
        contentHeaderConfig: .init(
          appIconAndTextData: AppIconAndTextData(
            appIcon: ThemeManager.shared.image.logoEuDigitalIndentityWallet
          ),
          description: .dataSharingTitle
        ),
        warning: nil,
        requestsUserImage: false
      )
    )
  }

  /// Accept waits for the user to acknowledge the warning, as Share does in the app.
  public var canAccept: Bool {
    viewState.warning == nil || isRiskAcknowledged
  }

  /// Asks for the wallet PIN or biometrics before anything of the request is loaded. The view calls it
  /// on every appearance, so it does nothing once the user has authenticated.
  public func initialize() {
    guard !isRequestAuthorized, !showBiometryView else { return }
    showBiometryView = true
  }

  /// The first authentication loads and shows the request; the one after Accept sends the response.
  /// Only the success that closes the presented biometry screen counts, so a second signal from the
  /// same screen cannot stand in for Accept.
  public func handleBiometryAuthenticated() {
    guard showBiometryView else { return }
    showBiometryView = false
    let isAccepting = isRequestAuthorized
    isRequestAuthorized = true
    Task {
      if isAccepting {
        await acceptVerification()
      } else {
        await loadRequest()
      }
    }
  }

  func loadRequest() async {
    do {
      let uiModel = try await interactor.loadRequestData(request: request)
      options = uiModel.options

      setState {
        $0.copy(
          options: uiModel.options.map { $0.documents.toRequestItems() },
          selectedOptionIndex: 0,
          isLoading: false,
          contentHeaderConfig: .init(
            appIconAndTextData: AppIconAndTextData(
              appIcon: ThemeManager.shared.image.logoEuDigitalIndentityWallet
            ),
            description: .dataSharingTitle,
            mainText: .dataSharingRequest,
            relyingPartyData: RelyingPartyData(
              isVerified: uiModel.isRelyingPartyVerified,
              name: .custom(uiModel.issuerName),
              description: .requestsTheFollowing
            )
          ),
          warning: uiModel.isRelyingPartyVerified ? nil : .accessCertificateNotTrusted,
          requestsUserImage: uiModel.options.first?.requestsUserImage ?? false
        )
      }
    } catch let error {
      setState {
        $0.copy(
          errorMessage: error.localizedDescription,
          isLoading: false
        )
      }
    }
  }

  /// Selects the option Accept sends; the portrait notice follows it.
  public func onOptionSelected(index: Int) {
    guard options.indices.contains(index) else { return }
    setState { $0.copy(selectedOptionIndex: index, requestsUserImage: options[index].requestsUserImage) }
  }

  /// Sends the selected option, unless a warning is still waiting for the user's acknowledgement.
  func acceptVerification() async {
    guard canAccept, options.indices.contains(viewState.selectedOptionIndex) else { return }
    let selection = options[viewState.selectedOptionIndex].selection
    setState {
      $0.copy(
        isLoading: true
      )
    }

    do {
      try await interactor.acceptVerification(request: request, selection: selection)
    } catch {
      setState {
        $0.copy(
          errorMessage: error.localizedDescription,
          isLoading: false
        )
      }
    }
  }

  /// Asks for the PIN or biometrics that send the response, after a confirmation when the selected option includes a
  /// picture of the holder.
  public func onAcceptClick() {
    guard viewState.requestsUserImage else {
      showBiometryView = true
      return
    }
    isUserImageConfirmationShowing = true
  }

  /// Asks for the PIN or biometrics that send the response, once the user has confirmed sending the portrait.
  public func onUserImageShareConfirmed() {
    isUserImageConfirmationShowing = false
    showBiometryView = true
  }

  public func cancelRequest() {
    Task { await interactor.cancelRequest(request: request) }
  }

  /// The login texts before the request is shown, the confirmation texts after Accept. Neither has a back
  /// action: `ProviderBiometryRouter.pop()` is the success signal.
  public func createBiometryConfig() -> UIConfig.Biometry {
    guard isRequestAuthorized else {
      return UIConfig.Biometry(
        navigationTitle: .enterYourPin,
        title: .loginTitle,
        caption: .loginCaption,
        quickPinOnlyCaption: .loginCaptionQuickPinOnly,
        navigationSuccessType: .pop,
        navigationBackType: nil,
        isPreAuthorization: true,
        shouldInitializeBiometricOnCreate: true,
        displayNavigationBar: false
      )
    }
    return UIConfig.Biometry(
      navigationTitle: .biometryConfirmRequest,
      caption: .requestDataShareBiometryCaption,
      quickPinOnlyCaption: .requestDataShareQuickPinCaption,
      pinTextFieldTitle: .enterYourPin,
      navigationSuccessType: .pop,
      navigationBackType: nil,
      isPreAuthorization: false,
      shouldInitializeBiometricOnCreate: true,
      displayNavigationBar: false
    )
  }
}
