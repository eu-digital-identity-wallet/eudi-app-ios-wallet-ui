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

public struct BaseRequestView<Router: RouterHost>: View {

  @State private var viewModel: BaseRequestViewModel<Router>

  public init(with router: Router, viewModel: BaseRequestViewModel<Router>) {
    self._viewModel = State(wrappedValue: viewModel)
  }

  public var body: some View {
    ContentScreenView(
      padding: .zero,
      canScroll: true,
      errorConfig: viewModel.viewState.error,
      navigationTitle: .dataSharingRequest,
      toolbarContent: viewModel.toolbarContent()
    ) {
      BaseRequestViewContainer(
        viewState: viewModel.viewState,
        isRiskAcknowledged: $viewModel.isRiskAcknowledged,
        canShare: viewModel.canShare,
        onShare: viewModel.onShareClick,
        onSelectionChanged: { id in
          Task {
            await viewModel.onSelectionChanged(id: id)
          }
        },
        onCombinationSelected: { index in
          viewModel.onCombinationSelected(index: index)
        },
        onCombinationItemClick: { index, id in
          Task {
            await viewModel.onCombinationItemClick(combinationIndex: index, id: id)
          }
        },
        onCredentialChoiceToggled: { index, documentId in
          viewModel.onCredentialChoiceToggled(combinationIndex: index, documentId: documentId)
        }
      )
    }
    .task {
      if !viewModel.viewState.initialized {
        await viewModel.doWork()
      } else {
        await viewModel.onReappear()
      }
    }
    .alertView(
      isPresented: $viewModel.itemsChanged,
      title: .custom(""),
      message: .incompleteRequestDataSelection,
      actions: {
        Button(.okButton) {}
      }
    )
    .alertView(
      isPresented: $viewModel.isUserImageConfirmationShowing,
      title: .requestUserImageConfirmationTitle,
      message: .requestUserImageConfirmationMessage,
      actions: {
        Button(.shareButton) { viewModel.onUserImageShareConfirmed() }
        Button(.cancelButton, role: .cancel) {}
      }
    )
    .alertView(
      isPresented: $viewModel.isTrustBlockedAlertShowing,
      title: .presentationBlockedTitle,
      message: .presentationBlockedMessage,
      actions: {
        Button(.close) { viewModel.onTrustBlockedClose() }
      }
    )
  }
}

private struct BaseRequestViewContainer: View {

  @Environment(\.openURL) private var openURL

  let viewState: RequestViewState
  @Binding var isRiskAcknowledged: Bool
  let canShare: Bool
  let onShare: () -> Void
  let onSelectionChanged: (String) -> Void
  var onCombinationSelected: (Int) -> Void = { _ in }
  var onCombinationItemClick: (Int, String) -> Void = { _, _ in }
  var onCredentialChoiceToggled: (Int, String) -> Void = { _, _ in }

  @State private var scrollAreaHeight: CGFloat = .zero

  private var registrationWarning: RegistrationWarning? {
    guard viewState.initialized, !viewState.isLoading else { return nil }
    return viewState.registrationWarning
  }

  var body: some View {
    content()
  }

  @MainActor
  @ViewBuilder
  private func content() -> some View {
    let errorTitle =
      viewState.errorTitle
      ?? (viewState.items.isEmpty ? .requestDataNoDocument : nil)

    if viewState.isTrustBlocked {
      EmptyView()
    } else if let errorTitle {
      noDocumentsFound(errorTitle: errorTitle)
    } else {
      scrollableContent()
    }
  }

  @MainActor
  @ViewBuilder
  private func scrollableContent() -> some View {
    ScrollViewReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: SPACING_MEDIUM) {

          if let registration = viewState.relyingPartyRegistration {
            RelyingPartyRegistrationView(data: registration)
              .shimmer(isLoading: viewState.isLoading)
          }

          if viewState.items.requestsUserImage() {
            WarningNoticeView(message: .requestUserImageNotice)
          }

          titledSection(.requestRequestedDataTitle) {
            if viewState.combinations.count > 1 {
              combinationsContent(proxy: proxy)
            } else {
              singleCombinationContent(proxy: proxy)
            }
          }

          VSpacer.medium()
        }
        .padding(Theme.shared.dimension.padding)
      }
      .onGeometryChange(for: CGFloat.self) { geometry in
        geometry.size.height - geometry.safeAreaInsets.top - geometry.safeAreaInsets.bottom
      } action: { height in
        scrollAreaHeight = height
      }
      .safeAreaInset(edge: .bottom, spacing: .zero) {
        bottomBar()
      }
    }
  }

  /// The warning and Share stay in a bar over the bottom of the scroll area, so the claims of a document or group
  /// opened just above the bar would be out of sight. An opened item that fits above the bar is scrolled the least
  /// that shows it whole; a taller one is scrolled to the top, so its first claims show rather than its last.
  private func showOpened(_ id: String, height: CGFloat, with proxy: ScrollViewProxy) {
    withAnimation {
      proxy.scrollTo(id, anchor: height > scrollAreaHeight ? .top : nil)
    }
  }

  @MainActor
  @ViewBuilder
  private func bottomBar() -> some View {
    VStack(spacing: SPACING_MEDIUM) {
      if let registrationWarning {
        WarningAcknowledgementView(
          message: registrationWarning.message,
          acknowledgementText: registrationWarning.acknowledgement,
          isAcknowledged: $isRiskAcknowledged
        )
        .padding(.horizontal, Theme.shared.dimension.padding)
      }

      shareButton()
    }
    .padding(.top, SPACING_MEDIUM)
    .background(Theme.shared.color.background)
  }

  @MainActor
  @ViewBuilder
  private func singleCombinationContent(proxy: ScrollViewProxy) -> some View {
    ForEach(viewState.items.indices, id: \.self) { index in
      documentSection(
        viewState.items[index],
        scrollId: viewState.items[index].section.id,
        proxy: proxy,
        onItemClick: { onSelectionChanged($0) },
        choiceLocator: .credentialChoice("\(viewState.selectedCombinationIndex)_\(index)"),
        offersChoice: viewState.items.offersChoice(),
        isSelectedOption: true,
        onChoiceToggled: {
          onCredentialChoiceToggled(viewState.selectedCombinationIndex, viewState.items[index].section.id)
        }
      )
      .containChildrenAccessibility(
        locator: BaseRequestLocators.requestedDocument(index.string)
      )
    }

    if let transactionData = viewState.combinations.first?.transactionData {
      transactionDataSection(transactionData)
    }
  }

  @MainActor
  @ViewBuilder
  private func combinationsContent(proxy: ScrollViewProxy) -> some View {
    ForEach(viewState.combinations.indices, id: \.self) { index in
      WrapSelectableCardView(
        title: .requestCombinationTitle(["\(index + 1)", "\(viewState.combinations.count)"]),
        isSelected: index == viewState.selectedCombinationIndex,
        onSelected: { onCombinationSelected(index) },
        content: {
          VStack(alignment: .leading, spacing: SPACING_MEDIUM) {
            ForEach(viewState.combinations[index].documents.indices, id: \.self) { sectionIndex in
              documentSection(
                viewState.combinations[index].documents[sectionIndex],
                scrollId: "\(index):\(viewState.combinations[index].documents[sectionIndex].section.id)",
                proxy: proxy,
                onItemClick: { onCombinationItemClick(index, $0) },
                choiceLocator: .credentialChoice("\(index)_\(sectionIndex)"),
                offersChoice: viewState.combinations[index].documents.offersChoice(),
                isSelectedOption: index == viewState.selectedCombinationIndex,
                onChoiceToggled: {
                  onCredentialChoiceToggled(index, viewState.combinations[index].documents[sectionIndex].section.id)
                }
              )
            }

            if let transactionData = viewState.combinations[index].transactionData {
              transactionDataSection(transactionData)
            }
          }
        }
      )
      .containChildrenAccessibility(
        locator: BaseRequestLocators.requestedDocument(index.string)
      )
    }
  }

  /// A document's card, inside a checkbox card when its option offers a choice: the user's choice, disabled outside the
  /// selected option so that a choice always belongs to the option Share sends, or for a document the option always
  /// shares a ticked checkbox the user cannot change.
  @MainActor
  @ViewBuilder
  private func documentSection(
    _ section: RequestDataUiModel,
    scrollId: String,
    proxy: ScrollViewProxy,
    onItemClick: @escaping (String) -> Void,
    choiceLocator: BaseRequestLocators,
    offersChoice: Bool,
    isSelectedOption: Bool,
    onChoiceToggled: @escaping () -> Void
  ) -> some View {
    Group {
      if offersChoice {
        WrapSelectableCardView(
          title: .requestCredentialChoiceTitle,
          isSelected: section.isShared,
          allowsMultipleSelection: true,
          isEnabled: section.canChangeChoice(isInSelectedOption: isSelectedOption),
          isLoading: viewState.isLoading,
          accessibilityName: section.section.title,
          headerLocator: choiceLocator,
          onSelected: onChoiceToggled,
          content: {
            documentCard(section, scrollId: scrollId, proxy: proxy, onItemClick: onItemClick)
          }
        )
      } else {
        documentCard(section, scrollId: scrollId, proxy: proxy, onItemClick: onItemClick)
      }
    }
    .id(scrollId)
  }

  /// A document's card: its title, "View details" and, once opened, its claims. A document without claims is shared
  /// without rows: its card says that no details are requested and does not open.
  @MainActor
  @ViewBuilder
  private func documentCard(
    _ section: RequestDataUiModel,
    scrollId: String,
    proxy: ScrollViewProxy,
    onItemClick: @escaping (String) -> Void
  ) -> some View {
    WrapExpandableListView(
      header: .init(
        mainContent: .text(.custom(section.section.title)),
        supportingText: section.section.cardSupportingText
      ),
      items: section.section.listItems,
      backgroundColor: Theme.shared.color.groupedElevatedBackground,
      hideSensitiveContent: false,
      isExpandable: !section.section.listItems.isEmpty,
      isLoading: viewState.isLoading,
      onItemClick: { onItemClick($0.groupId) },
      onExpand: { headerId, height in
        showOpened(headerId ?? scrollId, height: height, with: proxy)
      }
    )
  }

  @MainActor
  @ViewBuilder
  private func titledSection<Content: View>(
    _ title: LocalizableStringKey,
    @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: SPACING_SMALL) {
      Text(title)
        .typography(Theme.shared.font.bodyMedium)
        .fontWeight(.semibold)
        .foregroundColor(Theme.shared.color.primaryLabel)
        .shimmer(isLoading: viewState.isLoading)

      VStack(alignment: .leading, spacing: SPACING_MEDIUM) {
        content()
      }
    }
  }

  @MainActor
  @ViewBuilder
  private func transactionDataSection(_ transactionData: RequestTransactionDataUiModel) -> some View {
    titledSection(.requestTransactionDataSectionTitle) {
      WrapExpandableListView(
        header: .init(
          mainContent: .text(.custom(transactionData.details.title)),
          supportingText: .viewDetails
        ),
        items: transactionData.details.listItems,
        backgroundColor: Theme.shared.color.groupedElevatedBackground,
        hideSensitiveContent: false,
        isLoading: viewState.isLoading,
        expandsWhen: true,
        onItemClick: { item in
          if let url = transactionData.documentUrlsByItemId[item.id] {
            openURL(url)
          }
        }
      )
    }
  }

  @MainActor
  @ViewBuilder
  private func shareButton() -> some View {
    WrapButtonView(
      style: .primary,
      title: .shareButton,
      isLoading: viewState.isLoading,
      isEnabled: canShare,
      onAction: onShare()
    )
    .combineChilrenAccessibility(
      locator: BaseRequestLocators.shareButton
    )
    .padding(.horizontal, SPACING_MEDIUM)
    .padding(.bottom, SPACING_LARGE_MEDIUM)
  }

  @MainActor
  @ViewBuilder
  private func noDocumentsFound(errorTitle: LocalizableStringKey) -> some View {
    VStack(spacing: .zero) {
      if let registration = viewState.relyingPartyRegistration {
        RelyingPartyRegistrationView(data: registration)
          .padding(.horizontal, Theme.shared.dimension.padding)
      }

      VStack(spacing: .zero) {
        Spacer()
        ContentEmptyView(
          title: errorTitle
        )
        Spacer()
      }
      .padding(.horizontal, Theme.shared.dimension.padding)
    }
  }
}

#Preview {
  let viewState = RequestViewState(
    isLoading: false,
    error: nil,
    errorTitle: nil,
    showMissingCredentials: false,
    items: RequestDataUiModel.mockData(),
    combinations: [.init(documents: RequestDataUiModel.mockData())],
    selectedCombinationIndex: 0,
    relyingParty: .custom("relying party"),
    isTrusted: true,
    allowShare: true,
    originator: .featureDashboardModule(.dashboard),
    initialized: true,
    relyingPartyRegistration: RelyingPartyRegistrationData(
      primary: RegisteredParty(
        name: .custom("NordicBank A/S"),
        identifier: .relyingPartyId(["rp:nordicbank:prod"]),
        isVerified: true
      ),
      privacyPolicyUrl: URL(string: "https://nordicbank.example/privacy"),
      intendedUse: .custom(
        "We will use your identity and age to verify you for a new current account. Your data will be used once to complete onboarding and to meet anti-money laundering requirements."
      )
    ),
    registrationWarning: nil,
    isTrustBlocked: false
  )

  ContentScreenView {
    BaseRequestViewContainer(
      viewState: viewState,
      isRiskAcknowledged: .constant(false),
      canShare: true,
      onShare: {},
      onSelectionChanged: { _ in }
    )
  }
}
