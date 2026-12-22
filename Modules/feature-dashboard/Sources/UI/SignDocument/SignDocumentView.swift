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
import feature_common

struct SignDocumentView<Router: RouterHost>: View {

  @State private var viewModel: SignDocumentViewModel<Router>

  public init(with viewModel: SignDocumentViewModel<Router>) {
    self._viewModel = State(wrappedValue: viewModel)
  }

  var body: some View {
    ContentScreenView(
      errorConfig: viewModel.viewState.error,
      navigationTitle: .signDocument,
      toolbarContent: viewModel.toolbarContent()
    ) {
      SignDocumentViewContainer(
        viewState: viewModel.viewState,
        action: { viewModel.onShowFilePicker() }
      )
      .fileImporter(
        isPresented: $viewModel.showFilePicker,
        allowedContentTypes: [.pdf],
        onCompletion: { result in
          switch result {
            case .success(let url):
              viewModel.onFileSelection(with: url)
            case .failure:
              viewModel.onFileSelectionFailure()
          }
        }
      )

      Spacer()
    }
  }
}

private struct SignDocumentViewContainer: View {

  let viewState: SignDocumentState
  let action: () -> Void

  var body: some View {
    content()
  }

  @MainActor
  @ViewBuilder
  private func content() -> some View {
    VStack(spacing: SPACING_LARGE) {
      HStack {
        Text(.signDocumentSubtitle)
          .typography(Theme.shared.font.bodyLarge)
          .foregroundColor(Theme.shared.color.primaryLabel)
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      WrapCardView {
        WrapListItemView(
          listItem: viewState.listItem
        ) {
          action()
        }
      }
    }
  }
}

#Preview {
  ContentScreenView {
    SignDocumentViewContainer(
      viewState: .init(
        listItem: .init(
          mainContent: .text(.selectDocument),
          trailingContent: .icon(Theme.shared.image.plus)
        ),
        error: nil
      ),
      action: {}
    )
  }
}
