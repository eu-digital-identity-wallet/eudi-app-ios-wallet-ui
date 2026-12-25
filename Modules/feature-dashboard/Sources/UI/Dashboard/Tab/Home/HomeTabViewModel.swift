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
import Observation

@Copyable
struct HomeTabState: ViewState {
  let username: String?
  let contentHeaderConfig: ContentHeaderConfig
  let phase: ScenePhase
  let pendingBleModalAction: Bool
}

@Observable
final class HomeTabViewModel<Router: RouterHost>: ViewModel<Router, HomeTabState> {

  @ObservationIgnored
  private let interactor: HomeTabInteractor
  @ObservationIgnored
  private let onUpdateToolbar: (ToolBarContent, LocalizableStringKey) -> Void

  @ObservationIgnored
  private var shareTask: Task<Void, Never>?

  var isAuthenticateAlertShowing: Bool = false
  var isAuthenticateModalShowing: Bool = false
  var isSignDocumentAlertShowing: Bool = false
  var isBleModalShowing: Bool = false

  init(
    router: Router,
    interactor: HomeTabInteractor,
    onUpdateToolbar: @escaping (ToolBarContent, LocalizableStringKey) -> Void
  ) {
    self.interactor = interactor
    self.onUpdateToolbar = onUpdateToolbar
    super.init(
      router: router,
      initialState: .init(
        username: nil,
        contentHeaderConfig: .init(
          appIconAndTextData: AppIconAndTextData(
            appIcon: ThemeManager.shared.image.logoEuDigitalIndentityWallet
          )
        ),
        phase: .active,
        pendingBleModalAction: false
      )
    )
  }

  /// The tabs share the toolbar, so a tab that is no longer on screen leaves it alone.
  func onCreate() async {
    let username = await interactor.fetchUsername()
    guard !Task.isCancelled else { return }
    setState { $0.copy(username: getUserName(username)) }
    onUpdateToolbar(
      .init(
        trailingActions: nil,
        leadingActions: [
          .init(
            image: Theme.shared.image.menuIcon,
            accessibilityLocator: ToolbarLocators.menuButton,
            accessibilityLabel: .menuIconDescription
          ) {
            self.onMyWallet()
          }
        ]
      ),
      .home
    )
  }

  func toggleAuthenticateAlert() {
    isAuthenticateAlertShowing.toggle()
  }

  func toggleAuthenticateModal() {
    isAuthenticateModalShowing.toggle()
  }

  func toggleSignDocumentAlert() {
    isSignDocumentAlertShowing.toggle()
  }

  func openSignDocument() {
    router.push(with: .featureDashboardModule(.signDocument))
  }

  func onShowScanner() {
    router.push(with: .featureCommonModule(.qrScanner(config: ScannerUiConfig(flow: .presentation))))
  }

  func onShare() {

    guard shareTask == nil else { return }

    shareTask = Task { [weak self, interactor] in

      let state = await interactor.getBleAvailability()

      guard let self else { return }
      defer { shareTask = nil }

      switch state {
      case .available:
        self.router.push(
          with: .featureProximityModule(
            .proximityConnection(
              presentationCoordinator: await self.interactor.getWalletKitController().startProximityPresentation(),
              originator: .featureDashboardModule(.dashboard)
            )
          )
        )
      case .noPermission, .disabled, .unavailable:
        self.toggleBleModal()
      }
    }
  }

  func toggleBleModal() {
    guard viewState.phase == .active else {
      setState { $0.copy(pendingBleModalAction: true) }
      return
    }
    isBleModalShowing = !isBleModalShowing
  }

  func onBleSettings() {
    toggleBleModal()
    Task { await interactor.openBleSettings() }
  }

  func setPhase(with phase: ScenePhase) {
    setState { $0.copy(phase: phase) }
    if phase == .active && viewState.pendingBleModalAction {
      DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(500)) {
        self.setState { $0.copy(pendingBleModalAction: false) }
        self.toggleBleModal()
      }
    }
  }

  private func onMyWallet() {
    router.push(
      with: .featureDashboardModule(
        .sideMenu
      )
    )
  }

  private func getUserName(_ username: String) -> String {
    let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmedUsername.isEmpty ? "" : ", \(trimmedUsername)"
  }
}
