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

struct QuickPinView<Router: RouterHost>: View {

  @Environment(\.scenePhase) var scenePhase
  @State private var viewModel: QuickPinViewModel<Router>

  init(with viewModel: QuickPinViewModel<Router>) {
    self._viewModel = State(wrappedValue: viewModel)
  }

  var body: some View {
    ContentScreenView(
      navigationTitle: viewModel.viewState.navigationTitle,
      toolbarContent: viewModel.toolbarContent()
    ) {
      QuickPinViewContainer(
        viewState: viewModel.viewState,
        contentCaption: viewModel.contentCaption,
        uiPinInputField: $viewModel.uiPinInputField,
        onShowCancellationModal: { viewModel.onShowCancellationModal() }
      )
    }
    .dialogCompat(
      .quickPinUpdateCancellationTitle,
      isPresented: $viewModel.isCancelModalShowing,
      actions: {
        Button(.cancelButton, role: .destructive) {
          viewModel.onPop()
        }
        Button(.quickPinUpdateCancellationContinue, role: .cancel) {
          viewModel.onShowCancellationModal()
        }
      },
      message: {
        Text(.quickPinUpdateCancellationCaption)
      }
    )
    .task {
      await viewModel.initialize()
    }
    .onChange(of: scenePhase) {
      Task { await viewModel.setPhase(with: scenePhase) }
    }
  }
}

private struct QuickPinViewContainer: View {

  let viewState: QuickPinState
  let contentCaption: LocalizableStringKey?
  @Binding var uiPinInputField: String
  let onShowCancellationModal: () -> Void

  var body: some View {
    content()
  }

  @MainActor
  @ViewBuilder
  private func content() -> some View {
    ContentHeaderView(
      config: ContentHeaderConfig(
        appIconAndTextData: AppIconAndTextData(
          appIcon: ThemeManager.shared.image.logoEuDigitalIndentityWallet
        )
      )
    )

    VSpacer.small()

    ContentTitleView(
      title: viewState.title,
      accessibilityTitle: QuickPinLocators.quickPinTitle,
      titleWeight: .bold,
      caption: contentCaption,
      captionWeight: .semibold
    )

    if viewState.config.isUpdateFlow {
      VSpacer.small()
    } else {
      VSpacer.extraLarge()
    }

    pinView()

    Spacer()
  }

  @MainActor
  @ViewBuilder
  private func pinView() -> some View {
    let hasError = viewState.pinError != nil || viewState.isLockedOut

    VStack(spacing: .zero) {

      if let deviceLockNotice = viewState.deviceLockNotice {
        WarningNoticeView(message: deviceLockNotice)
        VSpacer.mediumSmall()
      }

      PinTextFieldView(
        pinTitle: viewState.pinTextFieldTitle,
        accessibilityName: viewState.pinTextFieldTitle,
        numericText: $uiPinInputField,
        maxDigits: viewState.quickPinSize,
        isSecureEntry: true,
        canFocus: .constant(!viewState.isLockedOut),
        shouldUseFullScreen: false,
        hasError: hasError,
        isDisabled: viewState.isLockedOut || viewState.isDeviceLockRequired
      )

      VSpacer.mediumSmall()

      if let lockoutMessage = viewState.lockoutMessage {
        HStack {
          Text(lockoutMessage)
            .typography(Theme.shared.font.bodySmall)
            .foregroundColor(Theme.shared.color.red)
            .multilineTextAlignment(.leading)
          Spacer()
        }
      } else if let error = viewState.pinError {
        HStack {
          Text(error)
            .typography(Theme.shared.font.bodySmall)
            .foregroundColor(Theme.shared.color.red)
          Spacer()
        }
      }
    }
  }
}

#Preview {
  let viewState = QuickPinState(
    config: QuickPinUiConfig(flow: .setWithActivation),
    navigationTitle: .quickPinNavigationEnterPin,
    title: .quickPinSetTitle,
    caption: .quickPinSetCaptionOne,
    pinTextFieldTitle: .quickPinEnterPin,
    buttonImage: Theme.shared.image.chevronRight,
    successTitle: .quickPinSetTitle,
    successCaption: .quickPinSetSuccess,
    successButton: .quickPinSetSuccessButton,
    successNavigationType: .push(screen: .featureDashboardModule(.dashboard)),
    isCancellable: false,
    pinError: nil,
    step: .firstInput,
    quickPinSize: 6,
    isLockedOut: false,
    lockoutMessage: nil,
    deviceLockNotice: nil,
    isDeviceLockRequired: false
  )

  ContentScreenView {
    QuickPinViewContainer(
      viewState: viewState,
      contentCaption: viewState.caption,
      uiPinInputField: .constant("PinInput Field"),
      onShowCancellationModal: {}
    )
  }
}
