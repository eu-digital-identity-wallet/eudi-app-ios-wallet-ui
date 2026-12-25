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

struct ProximityConnectionView<Router: RouterHost>: View {

  @Environment(\.scenePhase) private var scenePhase

  @State private var viewModel: ProximityConnectionViewModel<Router>

  var contentSize: CGFloat = 0.0

  init(with viewModel: ProximityConnectionViewModel<Router>) {
    self._viewModel = State(wrappedValue: viewModel)
    self.contentSize = getScreenRect().width / 1.5
  }

  var body: some View {
    ContentScreenView(
      padding: .zero,
      errorConfig: viewModel.viewState.error,
      navigationTitle: .scannerQrTitlePresentation,
      toolbarContent: viewModel.toolbarContent()
    ) {
      ProximityConnectionViewContainer(
        viewState: viewModel.viewState,
        contentSize: contentSize
      )
    }
    .task {
      await viewModel.initialize()
    }
    .onChange(of: scenePhase, initial: true) {
      viewModel.setPhase(with: scenePhase)
    }
  }
}

private struct ProximityConnectionViewContainer: View {

  let viewState: ProxmityConnectivityState
  let contentSize: CGFloat

  var body: some View {
    content()
  }

  @MainActor
  @ViewBuilder
  private func content() -> some View {
    VStack(spacing: SPACING_LARGE_MEDIUM) {
      HStack {
        Text(.proximityConnectivityCaption)
          .typography(Theme.shared.font.bodyLarge)
          .foregroundStyle(Theme.shared.color.primaryLabel)
        Spacer()
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      Spacer()

      VStack(alignment: .center) {
        if let image = viewState.qrImage {
          Image(uiImage: image)
            .resizable()
            .transition(.opacity)
            .accessibilityLabel(Text(.qrCodeIconDescription))
        } else {
          ContentLoaderView(showLoader: .constant(true))
        }
      }
      .frame(width: contentSize, height: contentSize)

      Spacer()

      Divider()

      nfcFooter()
    }
    .padding(.top, SPACING_LARGE_MEDIUM)
    .padding(.horizontal, Theme.shared.dimension.padding)
  }

  @MainActor
  @ViewBuilder
  private func nfcFooter() -> some View {
    VStack(alignment: .center, spacing: SPACING_SMALL) {

      Theme.shared.image.ble
        .resizable()
        .scaledToFit()
        .frame(width: 36, height: 36)

      Text(.proximityConnectionBleDescription)
        .typography(Theme.shared.font.bodyMedium)
        .foregroundStyle(Theme.shared.color.primaryLabel)
    }
  }
}

#Preview("Loading") {
  let viewState = ProxmityConnectivityState(
    error: nil,
    qrImage: nil,
    originator: .featureStartupModule(.startup)
  )

  ContentScreenView(
    padding: .zero,
    canScroll: true
  ) {
    ProximityConnectionViewContainer(
      viewState: viewState,
      contentSize: 0.0
    )
  }
}

#Preview {
  let viewState = ProxmityConnectivityState(
    error: nil,
    qrImage: UIImage(systemName: "qrcode"),
    originator: .featureStartupModule(.startup)
  )

  ContentScreenView(
    padding: .zero,
    canScroll: true
  ) {
    ProximityConnectionViewContainer(
      viewState: viewState,
      contentSize: 0.0
    )
  }
}
