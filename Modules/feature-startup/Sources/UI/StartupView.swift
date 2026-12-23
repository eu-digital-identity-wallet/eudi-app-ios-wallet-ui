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
import SwiftUI
import logic_ui
import logic_resources

struct StartupView<Router: RouterHost>: View {

  @State private var viewModel: StartupViewModel<Router>

  init(with viewModel: StartupViewModel<Router>) {
    self._viewModel = State(wrappedValue: viewModel)
  }

  var body: some View {
    ContentScreenView(
      padding: .zero,
      canScroll: false,
      background: Theme.shared.color.background
    ) {
      StartupViewContainer(
        viewState: viewModel.viewState,
        screenWidth: getScreenRect().width
      )
    }
    .task {
      await viewModel.initialize()
    }
    .alertView(
      isPresented: $viewModel.isSetupErrorAlertShowing,
      title: .genericErrorTitle,
      message: .custom(viewModel.viewState.setupError?.errorMessage ?? ""),
      actions: {
        Button(.tryAgain) { viewModel.onRetry() }
      }
    )
    .alertView(
      isPresented: $viewModel.isRecordsUnavailableAlertShowing,
      title: .recordsUnavailableTitle,
      message: .recordsUnavailableMessage,
      actions: {
        Button(.tryAgain, role: .cancel) { viewModel.onRetry() }
          .accessibilityIdentifier(StartupLocators.confirmDialogTryAgainButton.id)
        Button(.recordsUnavailableDeleteButton, role: .destructive) { viewModel.onDeleteUnreadableRecords() }
          .accessibilityIdentifier(StartupLocators.confirmDialogDeleteButton.id)
      }
    )
  }
}

private struct StartupViewContainer: View {

  let viewState: StartupState
  let screenWidth: CGFloat

  var body: some View {
    content()
  }

  @MainActor
  @ViewBuilder
  private func content() -> some View {
    ZStack {
      Theme.shared.image.logo
        .resizable().scaledToFit()
        .frame(width: screenWidth / 2.5)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .ignoresSafeArea(.all)
  }
}

#Preview {
  let viewState = StartupState(
    splashDuration: 10,
    setupError: nil
  )

  ContentScreenView(
    padding: .zero,
    canScroll: false,
    background: Theme.shared.color.accent
  ) {
    StartupViewContainer(viewState: viewState, screenWidth: 1080)
  }
}
