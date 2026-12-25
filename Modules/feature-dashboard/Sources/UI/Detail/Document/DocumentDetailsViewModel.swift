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
import logic_resources
import feature_common
import logic_core
import Observation

@Copyable
struct DocumentDetailsViewState: ViewState {
  let document: DocumentUIModel
  let isLoading: Bool
  let error: ContentErrorView.Config?
  let documentId: String
  let documentFieldsCount: Int
  let isBookmarked: Bool
  let isRevoked: Bool
  let documentCredentialsInfo: DocumentCredentialsInfoUi?
  let issuerDetailsCardDataUi: IssuerDocumentDetailsCardUIModel?
}

@Observable
final class DocumentDetailsViewModel<Router: RouterHost>: ViewModel<Router, DocumentDetailsViewState> {

  var isDeletionModalShowing: Bool = false
  var isTrustBlockedAlertShowing: Bool = false
  var isVisible = true
  var showReissuanceDialog: Bool = false
  var showBookmarkAlert = false

  @ObservationIgnored
  private let interactor: DocumentDetailsInteractor

  init(
    router: Router,
    interactor: DocumentDetailsInteractor,
    documentId: String
  ) {
    self.interactor = interactor
    super.init(
      router: router,
      initialState: .init(
        document: DocumentUIModel.mock(),
        isLoading: true,
        error: nil,
        documentId: documentId,
        documentFieldsCount: 0,
        isBookmarked: false,
        isRevoked: false,
        documentCredentialsInfo: nil,
        issuerDetailsCardDataUi: nil
      )
    )
  }

  func fetchDocumentDetails() async {

    let documentId = viewState.documentId

    let state = await interactor.fetchStoredDocument(documentId: documentId)

    switch state {

    case .success(
      let document,
      let issuerDetailsCardDataUi,
      let documentCredentialsInfo,
      let isBookmarked,
      let isRevoked
    ):
      self.setState {
        $0.copy(
          document: document.copy(documentFields: document.toggleVisibility(isVisible: isVisible)),
          isLoading: false,
          documentFieldsCount: document.documentFields.count,
          isBookmarked: isBookmarked,
          isRevoked: isRevoked,
          documentCredentialsInfo: documentCredentialsInfo,
          issuerDetailsCardDataUi: issuerDetailsCardDataUi
        ).copy(error: nil)
      }
    case .failure(let error):
      self.setState {
        $0.copy(
          isLoading: true,
          error: .init(
            description: .custom(error.errorMessage),
            cancelAction: self.pop()
          )
        )
      }
    }
  }

  func pop() {
    isDeletionModalShowing = false
    router.popTo(with: .featureDashboardModule(.dashboard))
  }

  func onContinue() {
    router.push(with: .featureDashboardModule(.dashboard))
  }

  func onDeleteDocument() {
    isDeletionModalShowing = false
    onDocumentDelete(with: viewState.document.type, and: viewState.document.id)
  }

  func onShowDeleteModal() {
    isDeletionModalShowing = !isDeletionModalShowing
  }

  func issueNewDocument() {
    setState {
      $0.copy(
        isLoading: true
      )
    }
    Task {
      switch await interactor.reIssueDocument(identifier: viewState.documentId) {
      case .success:
        router.pop()
      case .issuerNotTrusted:
        setState { $0.copy(isLoading: false).copy(error: nil) }
        isTrustBlockedAlertShowing = true
      case .documentBlocked:
        self.onReIssueBlocked()
      case .reIssuanceTypeChanged:
        self.onReIssueTypeChanged()
      case .failure(let error):
        self.setState {
          $0.copy(
            isLoading: false,
            error: .init(
              description: .custom(error.errorMessage),
              cancelAction: self.setState { $0.copy(error: nil) },
              action: { self.issueNewDocument() }
            )
          )
        }
      }
    }
  }

  /// Shows the refusal with no retry, which would only repeat it, and reloads the details when it is closed,
  /// so the card shows the block, as the Android wallet does.
  private func onReIssueBlocked() {
    setState {
      $0.copy(
        isLoading: false,
        error: .init(
          description: .documentDetailsReIssueBlockedText,
          cancelAction: self.onReIssueBlockedClosed(),
          action: nil
        )
      )
    }
  }

  /// Shows the refusal of a re-issue whose type the issuer no longer offers. Closing it only dismisses the message,
  /// as the document itself did not change.
  private func onReIssueTypeChanged() {
    setState {
      $0.copy(
        isLoading: false,
        error: .init(
          description: .documentDetailsReIssueTypeChangedText,
          cancelAction: self.setState { $0.copy(error: nil) },
          action: nil
        )
      )
    }
  }

  /// Closes the refusal of a blocked document's re-issue and reads the document again, so its state is current.
  private func onReIssueBlockedClosed() {
    setState { $0.copy(error: nil) }
    Task { await fetchDocumentDetails() }
  }

  func saveBookmark(_ identifier: String) {
    Task {
      do {
        if viewState.isBookmarked {
          try await interactor.delete(identifier)
          self.setState {
            $0.copy(
              isBookmarked: false
            )
          }
        } else {
          try await interactor.save(identifier)
          self.setState {
            $0.copy(
              isBookmarked: true
            )
          }
        }
        self.showBookmarkAlert = true
      } catch {
        self.setState {
          $0.copy(
            error: .init(
              description: .custom(error.errorMessage),
              cancelAction: self.setState { $0.copy(error: nil) },
              action: {
                self.setState { $0.copy(error: nil) }
                self.saveBookmark(identifier)
              }
            )
          )
        }
      }
    }
  }

  func bookmarkAlertTitle() -> LocalizableStringKey {
    if viewState.isBookmarked {
      return .savedToFavorites
    } else {
      return .removedFromFavorites
    }
  }

  func bookmarkAlertMessage() -> LocalizableStringKey {
    if viewState.isBookmarked {
      return .savedToFavoritesMessage
    } else {
      return .removedFromFavoritesMessages
    }
  }

  func toolbarContent() -> ToolBarContent {
    .init(
      trailingActions: [
        .init(
          image: viewState.isBookmarked ? Theme.shared.image.bookmarkIconFill : Theme.shared.image.bookmarkIcon,
          accessibilityLocator: viewState.isBookmarked ? DocumentDetailsLocators.bookmarkIconFill : DocumentDetailsLocators.bookmarkIcon,
          accessibilityLabel: viewState.isBookmarked ? .bookmarkFilledIconDescription : .bookmarkIconDescription
        ) {
          self.saveBookmark(self.viewState.document.id)
        },
        .init(
          image: Theme.shared.image.ellipsisVertical,
          accessibilityLocator: DocumentDetailsLocators.reissueNavigationBarButton,
          accessibilityLabel: .moreIconDescription
        ) {
          self.showReissuanceDialog.toggle()
        }
      ],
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

  func handleRefreshNotification(for payload: [AnyHashable: Any]?) {
    Task {
      await fetchDocumentDetails()
    }
  }

  func handleReIssuanceNotification(for payload: [AnyHashable: Any]?) {
    guard
      let payload,
      let dict = payload as? [String: [String]],
      let ids = dict["ids"]
    else {
      return
    }
    if ids.contains(viewState.documentId) {
      router.pop()
    }
  }

  func toggleIsVisible() {
    self.isVisible.toggle()
    self.toggleVisibility()
  }

  private func toggleVisibility() {
    let documentFields = viewState.document.toggleVisibility(
      isVisible: isVisible
    )
    self.setState {
      $0.copy(
        document: viewState.document.copy(
          documentFields: documentFields
        )
      )
    }
  }

  private func onDocumentDelete(with type: DocumentTypeIdentifier, and id: String) {
    Task {

      self.setState { $0.copy(isLoading: true).copy(error: nil) }

      let state = await interactor.deleteDocument(with: id, and: type)

      switch state {
      case .success(let shouldReboot):
        if shouldReboot {
          self.onReboot()
        } else {
          self.pop()
        }
      case .failure(let error):
        self.setState {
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
  }

  private func onReboot() {
    isDeletionModalShowing = false
    router.popTo(with: .featureStartupModule(.startup))
  }
}
