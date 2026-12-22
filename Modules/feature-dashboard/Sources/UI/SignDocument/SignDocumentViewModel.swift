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
import logic_ui
import logic_resources
import Observation

@Copyable
struct SignDocumentState: ViewState {
  let listItem: ListItemData
  let error: ContentErrorView.Config?
}

@Observable
final class SignDocumentViewModel<Router: RouterHost>: ViewModel<Router, SignDocumentState> {

  var showFilePicker: Bool = false

  @ObservationIgnored
  private let interactor: DocumentSignInteractor

  init(
    router: Router,
    interactor: DocumentSignInteractor
  ) {
    self.interactor = interactor
    super.init(
      router: router,
      initialState: .init(
        listItem: .init(
          mainContent: .text(.selectDocument),
          trailingContent: .icon(Theme.shared.image.plus)
        ),
        error: nil
      )
    )
  }

  func toolbarContent() -> ToolBarContent {
    .init(
      trailingActions: [],
      leadingActions: [
        .init(
          image: Theme.shared.image.chevronLeft,
          accessibilityLocator: ToolbarLocators.chevronLeft
        ) {
          self.router.pop()
        }
      ]
    )
  }

  func onFileSelection(with url: URL) {
    setState { $0.copy(error: nil) }
    Task {
      switch await interactor.initiateSigning(url: url) {
      case .success:
        break
      case .failure(let error):
        setState {
          $0.copy(
            error: .init(
              description: .custom(error.errorMessage),
              cancelAction: self.dismissError(),
              action: { self.onFileSelection(with: url) }
            )
          )
        }
      }
    }
  }

  func onFileSelectionFailure() {
    setState { $0.copy(error: .init(cancelAction: self.dismissError())) }
  }

  func onShowFilePicker() {
    showFilePicker = true
  }

  private func dismissError() {
    setState { $0.copy(error: nil) }
  }
}
