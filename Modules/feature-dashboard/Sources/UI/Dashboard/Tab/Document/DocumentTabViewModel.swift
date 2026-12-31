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
import Foundation
import logic_ui
import logic_core
import feature_common
import Observation

@Copyable
struct DocumentTabState: ViewState {
  let isLoading: Bool
  /// The documents that are being deleted. The list stays marked as loading while it shows one of them.
  let deletingDocumentIds: Set<String>
  let documents: [DocumentCategory: [DocumentTabUIModel]]
  let filterUIModel: [FilterUISection]
  let lifecycle: Lifecycle
  let pendingDeletionDocument: DocumentTabUIModel?
  let highlightedDocumentIds: Set<String>
  let hasDefaultFilters: Bool
  let error: ContentErrorView.Config?

  var pendingDocumentTitle: String {
    pendingDeletionDocument?.value.title ?? ""
  }

  func isDeleting(in documents: [DocumentCategory: [DocumentTabUIModel]]) -> Bool {
    documents.values.joined().contains { deletingDocumentIds.contains($0.value.id) }
  }
}

extension DocumentTabState {
  enum Lifecycle {
    case tabActivePaused
    case tabNotActivePaused
    case active
  }
}

@Observable
final class DocumentTabViewModel<Router: RouterHost>: ViewModel<Router, DocumentTabState> {

  @ObservationIgnored
  private let interactor: DocumentTabInteractor
  @ObservationIgnored
  private let SEARCH_INPUT_DEBOUNCE = 250
  @ObservationIgnored
  private let HIGHLIGHT_DELAY: TimeInterval = 0.15
  @ObservationIgnored
  private let HIGHLIGHT_DURATION: TimeInterval = 1.25
  @ObservationIgnored
  private let onUpdateToolbar: (ToolBarContent, LocalizableStringKey) -> Void

  var isFilterModalShowing: Bool = false
  var isDeleteDeferredModalShowing: Bool = false
  var searchQuery: String = "" {
    didSet {
      debouncedSearchQuery.send(searchQuery)
    }
  }

  @ObservationIgnored
  private var filtersTask: Task<Void, Never>?
  @ObservationIgnored
  private var fetchTask: Task<Void, Never>?
  @ObservationIgnored
  private var debouncedSearchQuery = CurrentValueSubject<String, Never>("")
  @ObservationIgnored
  private var didApplyFilters = false
  @ObservationIgnored
  private var isInBackground = false
  /// Between `onAppear()` and `onDisappear()`. A hidden tab points out no issued document, and it leaves the toolbar,
  /// which the tabs share, to the one on screen.
  @ObservationIgnored
  private var isOnScreen = false

  init(
    router: Router,
    interactor: DocumentTabInteractor,
    onUpdateToolbar: @escaping (ToolBarContent, LocalizableStringKey) -> Void
  ) {
    self.interactor = interactor
    self.onUpdateToolbar = onUpdateToolbar
    super.init(
      router: router,
      initialState: .init(
        isLoading: true,
        deletingDocumentIds: [],
        documents: [:],
        filterUIModel: [],
        lifecycle: .tabNotActivePaused,
        pendingDeletionDocument: nil,
        highlightedDocumentIds: [],
        hasDefaultFilters: true,
        error: nil
      )
    )

    subscribeToSearch()
    onFiltersChangeState()
  }

  deinit {
    filtersTask?.cancel()
  }

  func onAppear() {
    isOnScreen = true
    updateToolBar()
    fetch()
  }

  func onDisappear() {
    isOnScreen = false
    stopFetching()
    self.setState { $0.copy(lifecycle: .tabNotActivePaused).copy(error: nil) }
  }

  /// Every call reads the list again. A load that is still running is stopped, so that its older list doesn't
  /// replace the newer one.
  ///
  /// The list isn't read while the filters are open or the app is in the background. It is read once they close or the
  /// user returns.
  func fetch() {
    guard !isFilterModalShowing, !isInBackground else { return }
    stopFetching()
    fetchTask = Task {

      let documents = await interactor.fetchDocuments(
        shouldRefreshCounters: viewState.lifecycle != .active
      )

      guard !Task.isCancelled else { return }

      await interactor.initializeFilters(filterableList: documents)
      await interactor.applyFilters()

      guard !Task.isCancelled else { return }

      setState {
        $0.copy(
          lifecycle: .active
        )
      }

      fetchTask = nil
    }
  }

  private func stopFetching() {
    fetchTask?.cancel()
    fetchTask = nil
  }

  func revertFilters() {
    Task {
      await interactor.revertFilters()
    }
  }

  func updateFilters(sectionID: String, filterID: String) {
    Task {
      await interactor.updateFilters(sectionID: sectionID, filterID: filterID)
    }
  }

  /// A load that is still running when the app leaves is stopped and repeated on return, like the one of a shown list.
  /// One that has started since the return goes on.
  func setPhase(with phase: ScenePhase) {
    isInBackground = phase == .background
    if phase == .active, isOnScreen, viewState.lifecycle != .active, fetchTask == nil {
      onAppear()
    }
    if phase == .background, viewState.lifecycle == .active || fetchTask != nil {
      onbackground()
    }
  }

  private func onbackground() {
    stopFetching()
    self.setState { $0.copy(lifecycle: .tabActivePaused) }
  }

  func onDocumentDetails(documentId: String) {
    router.push(
      with: .featureDashboardModule(
        .documentDetails(id: documentId)
      )
    )
  }

  func onDeleteDeferredDocument(with document: DocumentTabUIModel) {
    guard !viewState.deletingDocumentIds.contains(document.value.id) else { return }
    setState { $0.copy(pendingDeletionDocument: document) }
    toggleDeleteDeferredModal()
  }

  func toggleDeleteDeferredModal() {
    isDeleteDeferredModalShowing = !isDeleteDeferredModalShowing
  }

  func deleteDeferredDocument() {

    toggleDeleteDeferredModal()

    guard let document = viewState.pendingDeletionDocument else {
      return
    }

    setState { $0.copy(pendingDeletionDocument: nil) }
    deleteDeferredDocument(with: document.value.id)
  }

  private func deleteDeferredDocument(with documentId: String) {

    setState {
      $0.copy(
        isLoading: true,
        deletingDocumentIds: $0.deletingDocumentIds.union([documentId])
      )
      .copy(error: nil)
    }

    Task {

      let state = await interactor.deleteDeferredDocument(with: documentId)

      switch state {
      case .success:
        setState { $0.copy(deletingDocumentIds: $0.deletingDocumentIds.subtracting([documentId])) }
        handleRefreshotification()
      case .noDocuments:
        router.popTo(with: .featureStartupModule(.startup))
      case .failure(let error):
        showDeletionError(error, documentId: documentId)
      }
    }
  }

  private func showDeletionError(_ error: Error, documentId: String) {
    let onDismiss: () -> Void = { [weak self] in self?.dismissError() }
    setState {
      $0.copy(
        isLoading: false,
        deletingDocumentIds: $0.deletingDocumentIds.subtracting([documentId]),
        error: .init(
          description: .custom(error.errorMessage),
          cancelAction: onDismiss(),
          action: { [weak self] in self?.deleteDeferredDocument(with: documentId) }
        )
      )
    }
  }

  /// Reads the list again: the document may be gone although its deletion failed.
  private func dismissError() {
    setState { $0.copy(error: nil) }
    fetch()
  }

  func onAdd() {
    router.push(
      with: .featureDashboardModule(
        .issuanceOption
      )
    )
  }

  func showFilters() {
    isFilterModalShowing = true
    onbackground()
  }

  func applyFilters() {
    didApplyFilters = true
    isFilterModalShowing = false
    Task {
      await interactor.applyFilters()
      fetchAfterFilters()
    }
  }

  func onFiltersDismissed() {
    guard !didApplyFilters else {
      didApplyFilters = false
      return
    }
    Task {
      await interactor.revertFilters()
      fetchAfterFilters()
    }
  }

  /// Reads the list again once the choice made in the sheet is applied or dropped. A load would apply it in either
  /// case, or not at all when it is stopped. The tab may have left the screen by then.
  private func fetchAfterFilters() {
    guard isOnScreen else { return }
    fetch()
  }

  /// The running load may have read the list before the change, so it starts again too.
  func handleRefreshotification() {
    if viewState.lifecycle == .active || fetchTask != nil {
      fetch()
    }
  }

  private func subscribeToSearch() {
    debouncedSearchQuery
      .dropFirst()
      .debounce(for: .milliseconds(SEARCH_INPUT_DEBOUNCE), scheduler: RunLoop.main)
      .removeDuplicates()
      .sink { [weak self] query in
        guard let self = self else { return }
        Task {
          await self.interactor.applySearch(query: query)
        }
      }.store(in: &cancellables)
  }

  private func onFiltersChangeState() {
    filtersTask = Task { [weak self, interactor] in
      for await state in await interactor.onFilterChangeState() {
        self?.onFiltersChanged(state)
      }
    }
  }

  private func onFiltersChanged(_ state: DocumentFiltersPartialState) {
    switch state {
    case .filterApplyResult(let documents, let filterSections, let hasDefaultFilters):
      setState {
        $0.copy(
          isLoading: $0.isDeleting(in: documents),
          documents: documents,
          filterUIModel: filterSections,
          hasDefaultFilters: hasDefaultFilters
        )
      }
      closeDeletionDialogIfNoLongerDeferred(in: documents)
      highlightIssuedDocuments(in: documents)
      updateToolBar()
    case .filterUpdateResult(let filterSections):
      setState {
        $0.copy(
          filterUIModel: filterSections
        )
      }
    case .cancelled: break
    }
  }

  private func closeDeletionDialogIfNoLongerDeferred(in documents: [DocumentCategory: [DocumentTabUIModel]]) {
    guard
      isDeleteDeferredModalShowing,
      let pendingDeletionId = viewState.pendingDeletionDocument?.id
    else {
      return
    }
    let isStillDeferred = documents.values.joined().contains {
      $0.id == pendingDeletionId && $0.value.state.isDeferred
    }
    guard !isStillDeferred else { return }
    isDeleteDeferredModalShowing = false
    setState { $0.copy(pendingDeletionDocument: nil) }
  }

  private func highlightIssuedDocuments(in documents: [DocumentCategory: [DocumentTabUIModel]]) {
    guard isOnScreen, !isFilterModalShowing else { return }
    let issued = documents.values.joined().filter { !$0.value.state.isDeferred }
    guard !issued.isEmpty else { return }

    Task {
      let ids = await interactor.markIssuedDocumentsSeen(Set(issued.map(\.id)))
      guard !ids.isEmpty else { return }
      let announcement = LocalizableStringKey.deferredDocumentsIssuedAnnouncement(
        [issued.filter { ids.contains($0.id) }.map(\.value.title).formatted(.list(type: .and))]
      ).toString

      try? await Task.sleep(seconds: HIGHLIGHT_DELAY)
      setState { $0.copy(highlightedDocumentIds: $0.highlightedDocumentIds.union(ids)) }
      AccessibilityNotification.Announcement(announcement).post()
      try? await Task.sleep(seconds: HIGHLIGHT_DURATION)
      setState { $0.copy(highlightedDocumentIds: $0.highlightedDocumentIds.subtracting(ids)) }
    }
  }

  private func onMyWallet() {
    router.push(
      with: .featureDashboardModule(
        .sideMenu
      )
    )
  }

  private func updateToolBar() {
    guard isOnScreen else { return }
    self.onUpdateToolbar(
      .init(
        trailingActions: [
          .init(
            image: Theme.shared.image.plus,
            accessibilityLocator: DocumentTabLocators.plusButton,
            accessibilityLabel: .addIconDescription,
            tintColor: Theme.shared.color.accent
          ) {
            self.onAdd()
          },
          .init(
            image: Theme.shared.image.filterMenuIcon,
            accessibilityLocator: DocumentTabLocators.filterButton,
            accessibilityLabel: .filtersIconDescription,
            hasIndicator: !viewState.hasDefaultFilters,
            disabled: viewState.filterUIModel.isEmpty
          ) {
            self.showFilters()
          }
        ],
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
      .documents
    )
  }
}
