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
import logic_resources
import logic_ui
import feature_common
import feature_presentation

struct RequestAuthorizationView: View {

  @State private var viewModel: RequestAuthorizationViewModel
  @State private var scrollAreaHeight: CGFloat = .zero

  init(with viewModel: RequestAuthorizationViewModel) {
    self._viewModel = State(wrappedValue: viewModel)
  }

  var body: some View {
    NavigationStack {
      VStack(alignment: .center) {
        if !viewModel.viewState.options.isEmpty, viewModel.viewState.errorMessage == nil {
          contentView(viewState: viewModel.viewState)
        } else {
          noDocumentsFound()
        }
      }
      .navigationDestination(isPresented: $viewModel.showBiometryView) {
        CommonRouter.resolve(
          module: .biometry(config: viewModel.createBiometryConfig()),
          host: ProviderBiometryRouter(
            onPop: viewModel.handleBiometryAuthenticated
          )
        )
      }
      .shimmer(isLoading: viewModel.viewState.isLoading)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .alertView(
        isPresented: $viewModel.isUserImageConfirmationShowing,
        title: .requestUserImageConfirmationTitle,
        message: .requestUserImageConfirmationMessage,
        actions: {
          Button(.shareButton) { viewModel.onUserImageShareConfirmed() }
          Button(.cancelButton, role: .cancel) {}
        }
      )
      .onAppear {
        viewModel.initialize()
      }
    }
  }

  @ViewBuilder
  private func contentView(
    viewState: RequestAuthorizationViewState
  ) -> some View {
    VStack(spacing: SPACING_SMALL) {
      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: .zero) {
            ContentHeaderView(
              config: viewState.contentHeaderConfig
            )
            .padding(.horizontal, Theme.shared.dimension.padding)

            VStack(alignment: .leading, spacing: SPACING_MEDIUM) {
              if viewState.requestsUserImage {
                WarningNoticeView(message: .requestUserImageNotice)
              }

              if let documents = viewState.options.first, viewState.options.count == 1 {
                ForEach(documents.indices, id: \.self) { index in
                  documentCard(documents[index], scrollId: documents[index].id, proxy: proxy)
                    .containChildrenAccessibility(
                      locator: BaseRequestLocators.requestedDocument(index.string)
                    )
                }
              } else {
                optionCards(viewState: viewState, proxy: proxy)
              }
            }
            .padding(.horizontal, Theme.shared.dimension.padding)
            .padding(.top, SPACING_MEDIUM)
            .padding(.bottom, SPACING_SMALL)
          }
          .shimmer(isLoading: viewState.isLoading)
        }
        .onGeometryChange(for: CGFloat.self) { geometry in
          geometry.size.height - geometry.safeAreaInsets.top - geometry.safeAreaInsets.bottom
        } action: { height in
          scrollAreaHeight = height
        }
      }

      actionButtonsFooter()
    }
  }

  /// The ways to answer the request when the wallet holds more than one document of a requested type, as the
  /// request screen offers its options: a radio button on each, the first selected.
  @ViewBuilder
  private func optionCards(viewState: RequestAuthorizationViewState, proxy: ScrollViewProxy) -> some View {
    ForEach(viewState.options.indices, id: \.self) { optionIndex in
      WrapSelectableCardView(
        title: .requestCombinationTitle(["\(optionIndex + 1)", "\(viewState.options.count)"]),
        isSelected: optionIndex == viewState.selectedOptionIndex,
        isLoading: viewState.isLoading,
        onSelected: { viewModel.onOptionSelected(index: optionIndex) },
        content: {
          VStack(alignment: .leading, spacing: SPACING_MEDIUM) {
            ForEach(viewState.options[optionIndex]) { document in
              documentCard(document, scrollId: "\(optionIndex):\(document.id)", proxy: proxy)
            }
          }
        }
      )
      .containChildrenAccessibility(
        locator: BaseRequestLocators.requestedDocument(optionIndex.string)
      )
    }
  }

  /// A requested document's card: its name, "View details" and, once opened, the requested claims.
  @ViewBuilder
  private func documentCard(
    _ document: AuthorizationUIRequestItem,
    scrollId: String,
    proxy: ScrollViewProxy
  ) -> some View {
    WrapExpandableListView(
      header: .init(
        mainContent: .text(.custom(document.section.title)),
        supportingText: .viewDetails
      ),
      items: document.section.listItems,
      backgroundColor: Theme.shared.color.groupedElevatedBackground,
      hideSensitiveContent: false,
      isLoading: viewModel.viewState.isLoading,
      onExpand: { headerId, height in
        showOpened(headerId ?? scrollId, height: height, with: proxy)
      }
    )
    .id(scrollId)
  }

  /// The sheet's buttons, and its warning when one is shown, stay fixed below a short scroll area, so the claims
  /// of a document or group opened near the scroll area's bottom edge would be out of sight. An opened item that
  /// fits is scrolled the least that shows it whole, which keeps as much of the requester in view as there is room
  /// for; a taller one is scrolled to the top, so its first claims show rather than its last.
  private func showOpened(_ id: String, height: CGFloat, with proxy: ScrollViewProxy) {
    withAnimation {
      proxy.scrollTo(id, anchor: height > scrollAreaHeight ? .top : nil)
    }
  }

  @ViewBuilder
  private func noDocumentsFound() -> some View {
    VStack(spacing: .zero) {
      ContentHeaderView(
        config: viewModel.viewState.contentHeaderConfig
      )
      .padding(.horizontal, Theme.shared.dimension.padding)
      VStack(spacing: .zero) {
        Spacer()
        if let errorMessage = viewModel.viewState.errorMessage {
          ContentEmptyView(
            title: .custom(errorMessage)
          )
        } else {
          ContentEmptyView(
            title: .requestDataNoDocument
          )
        }
        Spacer()
      }
      .padding(.horizontal, Theme.shared.dimension.padding)
      .padding(.top, Theme.shared.dimension.padding)
    }
  }

  @ViewBuilder
  private func actionButtonsFooter() -> some View {
    VStack(spacing: SPACING_MEDIUM) {
      if let warning = viewModel.viewState.warning, viewModel.viewState.errorMessage == nil {
        WarningAcknowledgementView(
          message: warning.message,
          acknowledgementText: warning.acknowledgement,
          isAcknowledged: $viewModel.isRiskAcknowledged
        )
        .padding(.horizontal, Theme.shared.dimension.padding)
      }
      actionButtons()
        .padding(.horizontal, Theme.shared.dimension.padding)
        .padding(.bottom, SPACING_MEDIUM)
    }
    .background(Theme.shared.color.background)
  }

  @ViewBuilder
  private func actionButtons() -> some View {
    VStack(alignment: .center, spacing: SPACING_SMALL) {
      if viewModel.viewState.errorMessage == nil {
        acceptButton()
      }

      cancelButton()
    }
    .frame(maxWidth: .infinity)
  }

  @ViewBuilder
  private func acceptButton() -> some View {
    WrapButtonView(
      style: .primary,
      title: .documentProviderExtensionAcceptButton,
      isLoading: viewModel.viewState.isLoading,
      isEnabled: viewModel.canAccept,
      onAction: {
        viewModel.onAcceptClick()
      }()
    )
  }

  @ViewBuilder
  private func cancelButton() -> some View {
    WrapButtonView(
      style: .error,
      title: .documentProviderExtensionRejectButton,
      onAction: {
        viewModel.cancelRequest()
      }()
    )
  }
}
