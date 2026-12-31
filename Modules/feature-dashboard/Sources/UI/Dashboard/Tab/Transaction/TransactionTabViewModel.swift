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
import Combine

@Copyable
struct TransactionTabState: ViewState {
  let isLoading: Bool
  let sections: [TransactionSectionUIModel]
  let filterUIModel: [FilterUISection]
  let lifecycle: Lifecycle
  let hasDefaultFilters: Bool
  let minStartDate: Date
  let maxEndDate: Date
  let error: ContentErrorView.Config?
}

extension TransactionTabState {
  enum Lifecycle {
    case tabActivePaused
    case tabNotActivePaused
    case active
  }
}

@Observable
final class TransactionTabViewModel<Router: RouterHost>: ViewModel<Router, TransactionTabState> {

  @ObservationIgnored
  private let interactor: TransactionTabInteractor
  @ObservationIgnored
  private let onUpdateToolbar: (ToolBarContent, LocalizableStringKey) -> Void
  @ObservationIgnored
  private let SEARCH_INPUT_DEBOUNCE = 250

  var isFilterModalShowing: Bool = false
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
  private var didApplyFilters = false
  @ObservationIgnored
  private var isInBackground = false
  /// Between `onAppear()` and `onDisappear()`. A hidden tab leaves the toolbar, which the tabs share, to the one on
  /// screen.
  @ObservationIgnored
  private var isOnScreen = false
  @ObservationIgnored
  private var debouncedSearchQuery = CurrentValueSubject<String, Never>("")

  init(
    router: Router,
    interactor: TransactionTabInteractor,
    onUpdateToolbar: @escaping (ToolBarContent, LocalizableStringKey) -> Void
  ) {
    self.interactor = interactor
    self.onUpdateToolbar = onUpdateToolbar
    super.init(
      router: router,
      initialState: .init(
        isLoading: true,
        sections: [],
        filterUIModel: [],
        lifecycle: .tabNotActivePaused,
        hasDefaultFilters: true,
        minStartDate: Date(),
        maxEndDate: Date(),
        error: nil
      )
    )

    onFiltersChangeState()
    subscribeToSearch()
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
    self.setState { $0.copy(lifecycle: .tabNotActivePaused) }
  }

  /// Every call reads the history again. A load that is still running is stopped, so that its older list doesn't
  /// replace the newer one.
  ///
  /// A load applies the filters, also those the user has only chosen in the open sheet. It therefore waits until the
  /// sheet is closed. In the background it waits until the user returns.
  func fetch() {
    guard !isFilterModalShowing, !isInBackground else { return }
    stopFetching()
    fetchTask = Task {

      do {
        let state = try await interactor.fetchTransactions()

        guard !Task.isCancelled else { return }

        switch state {
        case .success(let transactions, let minStartDate, let maxEndDate):

          await interactor.initializeFilters(
            filterableList: transactions,
            minStartDate: minStartDate,
            maxEndDate: maxEndDate
          )
          await interactor.applyFilters()

          guard !Task.isCancelled else { return }

          setState {
            $0.copy(
              isLoading: false,
              lifecycle: .active,
              minStartDate: minStartDate,
              maxEndDate: maxEndDate
            )
            .copy(error: nil)
          }
        case .failure(let error):
          showError(error)
        }
      } catch {
        guard !Task.isCancelled else { return }
        showError(error)
      }

      fetchTask = nil
    }
  }

  private func stopFetching() {
    fetchTask?.cancel()
    fetchTask = nil
  }

  /// The headings depend on the day, which changes at midnight or when the user sets another time or time zone.
  func handleDayChange() {
    guard viewState.lifecycle == .active || fetchTask != nil else { return }
    fetch()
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

  /// Reads the history again once the choice made in the sheet is applied or dropped. A load would apply it in either
  /// case, or not at all when it is stopped. The tab may have left the screen by then.
  private func fetchAfterFilters() {
    guard isOnScreen else { return }
    fetch()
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

  func updateDateFilters(
    sectionID: String,
    filterID: String,
    startDate: Date,
    endDate: Date
  ) {
    Task {
      await interactor.updateDateFilters(
        sectionID: sectionID,
        filterID: filterID,
        startDate: startDate,
        endDate: endDate
      )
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

  /// The tab is active also after a failed load, so that the next change of the day or return to the app reads the
  /// history again.
  private func showError(_ error: Error) {
    let onDismiss: () -> Void = { [weak self] in self?.dismissError() }
    setState {
      $0.copy(
        isLoading: false,
        lifecycle: .active,
        error: .init(
          description: .custom(error.errorMessage),
          cancelAction: onDismiss(),
          action: { [weak self] in self?.onRetry() }
        )
      )
    }
  }

  private func onRetry() {
    setState { $0.copy(isLoading: true).copy(error: nil) }
    fetch()
  }

  private func dismissError() {
    setState { $0.copy(error: nil) }
  }

  private func onMyWallet() {
    router.push(
      with: .featureDashboardModule(
        .sideMenu
      )
    )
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

  func onTransactionDetails(transactionId: String) {
    router.push(
      with: .featureDashboardModule(
        .transactionDetails(id: transactionId)
      )
    )
  }

  private func updateToolBar() {
    guard isOnScreen else { return }
    self.onUpdateToolbar(
      .init(
        trailingActions: [
          .init(
            image: Theme.shared.image.filterMenuIcon,
            accessibilityLocator: ToolbarLocators.filterButton,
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
      .historyTitle
    )
  }

  private func onFiltersChangeState() {
    filtersTask = Task { [weak self, interactor] in
      for await state in await interactor.onFilterChangeState() {
        self?.onFiltersChanged(state)
      }
    }
  }

  private func onFiltersChanged(_ state: TransactionFiltersPartialState) {
    switch state {

    case .filterApplyResult(let sections, let filterSections, let hasDefaultFilters):
      setState {
        $0.copy(
          sections: sections,
          filterUIModel: filterSections,
          hasDefaultFilters: hasDefaultFilters
        )
      }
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
}
