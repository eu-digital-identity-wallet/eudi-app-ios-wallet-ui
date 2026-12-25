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
import XCTest
import Cuckoo
@testable import logic_core
@testable import logic_resources
@testable import logic_ui
@testable import logic_business
@testable import feature_dashboard
@testable import logic_test
@testable import feature_test

final class TestDocumentTabViewModel: EudiTest {

  private var interactor: MockDocumentTabInteractor!
  private var filterResults: AsyncStream<DocumentFiltersPartialState>.Continuation!

  override func setUp() {
    super.setUp()
    interactor = MockDocumentTabInteractor()
    let (stream, continuation) = AsyncStream.makeStream(of: DocumentFiltersPartialState.self)
    filterResults = continuation
    stub(interactor) { mock in
      when(mock.onFilterChangeState()).thenReturn(stream)
      when(mock.fetchDocuments(shouldRefreshCounters: any())).thenReturn(FilterableList(items: []))
      when(mock.initializeFilters(filterableList: any())).thenDoNothing()
      when(mock.applyFilters()).thenDoNothing()
      when(mock.revertFilters()).thenDoNothing()
      when(mock.markIssuedDocumentsSeen(any())).thenReturn([])
    }
  }

  override func tearDown() {
    filterResults.finish()
    filterResults = nil
    interactor = nil
    super.tearDown()
  }

  @MainActor
  func testRefresh_WhenTheFiltersAreOpen_ThenTheListIsNotReloaded() async {
    // Given
    let viewModel = makeViewModel()
    viewModel.showFilters()

    // When
    viewModel.onAppear()
    viewModel.handleRefreshotification()
    try? await Task.sleep(seconds: 0.3)

    // Then
    verify(interactor, never()).fetchDocuments(shouldRefreshCounters: any())
  }

  /// 1. A load of the list starts.
  /// 2. A second one starts, and ends before the first.
  ///
  /// Expected result: the older list doesn't replace the newer one.
  @MainActor
  func testFetch_WhenAnOlderLoadEndsLast_ThenOnlyTheNewerListIsShown() async {
    // Given
    let older = HeldCall()
    let newer = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(loads: [(older, list("a")), (newer, list("b"))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.fetch()
    await older.waitUntilReached()
    viewModel.fetch()
    await newer.waitUntilReached()

    // When
    await newer.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    await older.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    let shownLists = await heldInteractor.shownLists
    XCTAssertEqual(shownLists, [list("b")])
  }

  /// The running load may have read the list before the change that the refresh reports.
  @MainActor
  func testRefresh_WhenTheFirstLoadIsRunning_ThenTheListIsReadAgain() async {
    // Given
    let first = HeldCall()
    let second = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(loads: [(first, list("a")), (second, list("b"))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await first.waitUntilReached()

    // When
    viewModel.handleRefreshotification()
    await first.end()
    await second.waitUntilReached()
    await second.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    let shownLists = await heldInteractor.shownLists
    XCTAssertEqual(shownLists, [list("b")])
  }

  @MainActor
  func testRefresh_WhenTheTabIsHidden_ThenTheListIsNotRead() async {
    // Given
    let viewModel = makeShownViewModel()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.onDisappear()

    // When
    viewModel.handleRefreshotification()
    try? await Task.sleep(seconds: 0.2)

    // Then
    verify(interactor, times(1)).fetchDocuments(shouldRefreshCounters: any())
  }

  /// An issuer that is new to the list has no filter yet, and its documents would stay hidden.
  @MainActor
  func testRefresh_WhenTheListIsShown_ThenItIsReadAgainWithTheFiltersForIt() async {
    // Given
    let loads = recordLoads()
    let viewModel = makeShownViewModel()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // When
    viewModel.handleRefreshotification()
    await waitUntil { loads.entries.count == 2 }

    // Then
    verify(interactor, times(2)).fetchDocuments(shouldRefreshCounters: any())
    verify(interactor, times(2)).initializeFilters(filterableList: any())
  }

  @MainActor
  func testOnFiltersDismissed_WhenTheChoiceIsNotConfirmed_ThenItIsDroppedBeforeTheListIsReadAgain() async {
    // Given
    let reverting = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(reverting: reverting)
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()

    // When
    viewModel.isFilterModalShowing = false
    viewModel.onFiltersDismissed()
    await reverting.waitUntilReached()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchDocuments", "applyFilters", "revertFilters"])

    // When
    await reverting.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(
      heldInteractor.calls.entries,
      ["fetchDocuments", "applyFilters", "revertFilters", "fetchDocuments", "applyFilters"]
    )
  }

  @MainActor
  func testOnFiltersDismissed_WhenTheTabIsHiddenMeanwhile_ThenItsListIsNotRead() async {
    // Given
    let reverting = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(reverting: reverting)
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()
    viewModel.isFilterModalShowing = false
    viewModel.onFiltersDismissed()
    await reverting.waitUntilReached()

    // When
    viewModel.onDisappear()
    await reverting.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchDocuments", "applyFilters", "revertFilters"])
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabNotActivePaused)
  }

  /// A document changes while Control Center is open. The app is on screen all the time.
  @MainActor
  func testRefresh_WhenControlCenterIsOpen_ThenTheListIsReadAgain() async {
    // Given
    let heldInteractor = StubDocumentTabInteractor()
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.setPhase(with: .inactive)

    // When
    viewModel.handleRefreshotification()
    await waitUntil { heldInteractor.calls.entries.count == 4 }

    // Then
    XCTAssertEqual(
      heldInteractor.calls.entries,
      ["fetchDocuments", "applyFilters", "fetchDocuments", "applyFilters"]
    )
  }

  /// 1. The user closes the filters without applying the choice.
  /// 2. The user leaves the app before the choice is dropped.
  ///
  /// Expected result: the list is read only when the user returns.
  @MainActor
  func testOnFiltersDismissed_WhenTheAppLeavesMeanwhile_ThenTheListIsReadOnReturn() async {
    // Given
    let reverting = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(reverting: reverting)
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()
    viewModel.isFilterModalShowing = false
    viewModel.onFiltersDismissed()
    await reverting.waitUntilReached()

    // When
    viewModel.setPhase(with: .background)
    await reverting.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchDocuments", "applyFilters", "revertFilters"])

    // When
    viewModel.setPhase(with: .active)
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(
      heldInteractor.calls.entries,
      ["fetchDocuments", "applyFilters", "revertFilters", "fetchDocuments", "applyFilters"]
    )
  }

  /// 1. The user applies a choice of filters.
  /// 2. The user leaves the app before the choice is applied.
  ///
  /// Expected result: the list is read only when the user returns.
  @MainActor
  func testApplyFilters_WhenTheAppLeavesMeanwhile_ThenTheListIsReadOnReturn() async {
    // Given
    let filtering = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(filtering: filtering)
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await filtering.waitUntilReached()
    viewModel.showFilters()
    viewModel.applyFilters()
    viewModel.onFiltersDismissed()

    // When
    viewModel.setPhase(with: .background)
    await filtering.end()
    await waitUntil { heldInteractor.calls.entries.count == 3 }
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchDocuments", "applyFilters", "applyFilters"])

    // When
    viewModel.setPhase(with: .active)
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(
      heldInteractor.calls.entries,
      ["fetchDocuments", "applyFilters", "applyFilters", "fetchDocuments", "applyFilters"]
    )
  }

  /// 1. The user applies a choice of filters.
  /// 2. The user opens the filters again before the list was read, which stops the load.
  ///
  /// Expected result: the choice was applied all the same.
  @MainActor
  func testApplyFilters_WhenTheNextSheetStopsTheLoad_ThenTheChoiceIsAppliedAllTheSame() async {
    // Given
    let first = HeldCall()
    let second = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(loads: [(first, list("a")), (second, list("b"))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await first.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()

    // When
    viewModel.applyFilters()
    viewModel.onFiltersDismissed()
    await second.waitUntilReached()
    viewModel.showFilters()
    await second.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchDocuments", "applyFilters", "applyFilters", "fetchDocuments"])
  }

  /// The last document was deleted. Without the empty list the filters would keep the old one.
  @MainActor
  func testFetch_WhenThereAreNoDocuments_ThenTheFiltersGetTheEmptyList() async {
    // Given
    let viewModel = makeViewModel()

    // When
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(viewModel.viewState.lifecycle, .active)
    verify(interactor).initializeFilters(filterableList: equal(to: FilterableList(items: [])))
    verify(interactor).applyFilters()
  }

  @MainActor
  func testSetPhase_WhenTheAppReturnsFromTheBackground_ThenTheListIsReadAgain() async {
    // Given
    let viewModel = makeShownViewModel()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // When
    viewModel.setPhase(with: .background)
    viewModel.handleRefreshotification()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabActivePaused)
    verify(interactor, times(1)).fetchDocuments(shouldRefreshCounters: any())

    // When
    viewModel.setPhase(with: .active)
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(viewModel.viewState.lifecycle, .active)
    verify(interactor, times(2)).fetchDocuments(shouldRefreshCounters: any())
  }

  @MainActor
  func testSetPhase_WhenTheAppLeavesDuringALoad_ThenTheListIsReadAgainOnReturn() async {
    // Given
    let stopped = HeldCall()
    let repeated = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(loads: [(stopped, list("a")), (repeated, list("b"))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await stopped.waitUntilReached()

    // When
    viewModel.setPhase(with: .background)
    await stopped.end()
    try? await Task.sleep(seconds: 0.2)
    viewModel.setPhase(with: .active)
    await repeated.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    let shownLists = await heldInteractor.shownLists
    XCTAssertEqual(shownLists, [list("b")])
  }

  /// 1. The user leaves the app while another screen covers the tab.
  /// 2. That screen closes in the background, which brings the tab back on screen.
  ///
  /// Expected result: the list is read only when the user returns.
  @MainActor
  func testOnAppear_WhenTheAppIsInTheBackground_ThenTheListIsReadOnReturn() async {
    // Given
    let heldInteractor = StubDocumentTabInteractor()
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.onDisappear()
    viewModel.setPhase(with: .background)

    // When
    viewModel.onAppear()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchDocuments", "applyFilters"])

    // When
    viewModel.setPhase(with: .active)
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchDocuments", "applyFilters", "fetchDocuments", "applyFilters"])
  }

  /// The user leaves the app while another tab is open.
  @MainActor
  func testSetPhase_WhenTheTabIsHidden_ThenTheListIsNotReadOnReturn() async {
    // Given
    let heldInteractor = StubDocumentTabInteractor()
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.onDisappear()

    // When
    viewModel.setPhase(with: .background)
    viewModel.setPhase(with: .active)
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabNotActivePaused)
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchDocuments", "applyFilters"])
  }

  /// 1. The user returns to the app, which starts a load.
  /// 2. The user opens Control Center and closes it before the load ends.
  /// 3. The user does the same once the list is shown.
  ///
  /// Expected result: the list is read once after the return.
  @MainActor
  func testSetPhase_WhenControlCenterClosesAfterTheReturn_ThenTheListIsNotReadAgain() async {
    // Given
    let first = HeldCall()
    let second = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(loads: [(first, list("a")), (second, list("b"))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await first.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.setPhase(with: .background)
    viewModel.setPhase(with: .active)
    await second.waitUntilReached()

    // When
    viewModel.setPhase(with: .inactive)
    viewModel.setPhase(with: .active)
    await second.end()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.setPhase(with: .inactive)
    viewModel.setPhase(with: .active)
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(heldInteractor.calls.entries, ["fetchDocuments", "applyFilters", "fetchDocuments", "applyFilters"])
  }

  /// The list was read, but the filters aren't applied to it yet.
  @MainActor
  func testOnDisappear_WhenTheFiltersAreBeingApplied_ThenTheTabStaysPaused() async {
    // Given
    let filtering = HeldCall()
    let viewModel = makeViewModel(interactor: StubDocumentTabInteractor(filtering: filtering))
    viewModel.onAppear()
    await filtering.waitUntilReached()

    // When
    viewModel.onDisappear()
    await filtering.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabNotActivePaused)
  }

  /// The tab counts as active only once it is back on screen.
  @MainActor
  func testOnDisappear_WhenALoadIsRunning_ThenItsListIsNotShownAndTheTabStaysPaused() async {
    // Given
    let load = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(loads: [(load, list("a"))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await load.waitUntilReached()

    // When
    viewModel.onDisappear()
    await load.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    let shownLists = await heldInteractor.shownLists
    XCTAssertEqual(shownLists, [])
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabNotActivePaused)
  }

  @MainActor
  func testShowFilters_WhenALoadIsRunning_ThenItsListWaitsUntilTheyClose() async {
    // Given
    let load = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(loads: [(load, list("a"))])
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await load.waitUntilReached()

    // When
    viewModel.showFilters()
    await load.end()
    try? await Task.sleep(seconds: 0.2)

    // Then
    let listsWhileOpen = await heldInteractor.shownLists
    XCTAssertEqual(listsWhileOpen, [])

    // When
    viewModel.isFilterModalShowing = false
    viewModel.onFiltersDismissed()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    let listsAfterwards = await heldInteractor.shownLists
    XCTAssertEqual(listsAfterwards.count, 1)
  }

  @MainActor
  func testOnFiltersDismissed_WhenClosedWithoutApplying_ThenReloadsTheListOnce() async {
    // Given
    let viewModel = makeShownViewModel()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()
    viewModel.handleRefreshotification()

    // When
    viewModel.isFilterModalShowing = false
    viewModel.onFiltersDismissed()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    verify(interactor, times(2)).fetchDocuments(shouldRefreshCounters: any())
  }

  @MainActor
  func testApplyFilters_WhenTheFiltersAreOpen_ThenClosesThemAndTheDismissalDoesNotReloadAgain() async {
    // Given
    let viewModel = makeShownViewModel()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.showFilters()

    // When
    viewModel.applyFilters()
    viewModel.onFiltersDismissed()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertFalse(viewModel.isFilterModalShowing)
    verify(interactor, times(2)).fetchDocuments(shouldRefreshCounters: any())
  }

  @MainActor
  func testDeferredIssuance_WhenAnIssuedRowWasNotPointedOutYet_ThenHighlightsItBriefly() async {
    // Given
    let viewModel = makeShownViewModel()
    stubUnseen(["a"])

    // When
    show([document("a"), document("b")])
    await waitUntil { !viewModel.viewState.highlightedDocumentIds.isEmpty }

    // Then
    XCTAssertEqual(viewModel.viewState.highlightedDocumentIds, ["a"])

    // When
    await waitUntil(seconds: 5) { viewModel.viewState.highlightedDocumentIds.isEmpty }

    // Then
    XCTAssertTrue(viewModel.viewState.highlightedDocumentIds.isEmpty)
  }

  @MainActor
  func testDeferredIssuance_WhenTheTabIsHidden_ThenNothingIsMarkedSeenOrHighlighted() async {
    // Given
    let viewModel = makeShownViewModel()
    viewModel.onDisappear()
    stubUnseen(["a"])

    // When
    show([document("a")])
    await waitUntil { !viewModel.viewState.documents.isEmpty }
    try? await Task.sleep(seconds: 0.1)

    // Then
    verify(interactor, never()).markIssuedDocumentsSeen(any())
    XCTAssertTrue(viewModel.viewState.highlightedDocumentIds.isEmpty)
  }

  @MainActor
  func testDeferredIssuance_WhenTheListIsShown_ThenOnlyTheIssuedRowsAreMarkedSeen() async {
    // Given
    let viewModel = makeShownViewModel()

    // When
    show([document("a", state: .pending), document("b", state: .failed), document("c")])
    await waitUntil { !viewModel.viewState.documents.isEmpty }
    try? await Task.sleep(seconds: 0.1)

    // Then
    verify(interactor).markIssuedDocumentsSeen(equal(to: ["c"]))
  }

  @MainActor
  func testDeferredIssuance_WhenNothingIssuedIsShown_ThenNothingIsMarkedSeen() async {
    // Given
    let viewModel = makeShownViewModel()

    // When
    show([document("a", state: .pending)])
    await waitUntil { !viewModel.viewState.documents.isEmpty }
    try? await Task.sleep(seconds: 0.1)

    // Then
    verify(interactor, never()).markIssuedDocumentsSeen(any())
  }

  @MainActor
  func testDeferredIssuance_WhenNoIssuedRowIsUnseen_ThenNothingIsHighlighted() async {
    // Given
    let viewModel = makeShownViewModel()

    // When
    show([document("a"), document("b")])
    await waitUntil { !viewModel.viewState.documents.isEmpty }
    try? await Task.sleep(seconds: 0.4)

    // Then
    XCTAssertTrue(viewModel.viewState.highlightedDocumentIds.isEmpty)
  }

  @MainActor
  func testDeferredIssuance_WhenTheFiltersAreOpen_ThenHighlightsOnlyAfterTheyClose() async {
    // Given
    let viewModel = makeShownViewModel()
    stubUnseen(["a"])
    viewModel.showFilters()

    // When
    show([document("a")])
    await waitUntil { !viewModel.viewState.documents.isEmpty }
    try? await Task.sleep(seconds: 0.4)

    // Then
    XCTAssertTrue(viewModel.viewState.highlightedDocumentIds.isEmpty)
    verify(interactor, never()).markIssuedDocumentsSeen(any())

    // When
    viewModel.isFilterModalShowing = false
    show([document("a")])
    await waitUntil { !viewModel.viewState.highlightedDocumentIds.isEmpty }

    // Then
    XCTAssertEqual(viewModel.viewState.highlightedDocumentIds, ["a"])
  }

  @MainActor
  func testDeferredIssuance_WhenTwoIssuedRowsAreUnseen_ThenBothAreHighlighted() async {
    // Given
    let viewModel = makeShownViewModel()
    stubUnseen(["a", "b"])

    // When
    show([document("a"), document("b"), document("c")])
    await waitUntil { !viewModel.viewState.highlightedDocumentIds.isEmpty }

    // Then
    XCTAssertEqual(viewModel.viewState.highlightedDocumentIds, ["a", "b"])
  }

  @MainActor
  func testDeferredIssuance_WhenTheDocumentAwaitingDeletionIsShownIssued_ThenClosesTheDeletionDialog() async {
    // Given
    let viewModel = makeViewModel()
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))

    // When
    show([document("a")])
    await waitUntil { !viewModel.isDeleteDeferredModalShowing }

    // Then
    XCTAssertFalse(viewModel.isDeleteDeferredModalShowing)
    XCTAssertNil(viewModel.viewState.pendingDeletionDocument)
  }

  @MainActor
  func testDeferredIssuance_WhenTheDocumentAwaitingDeletionIsNoLongerListed_ThenClosesTheDeletionDialog() async {
    // Given
    let viewModel = makeViewModel()
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))

    // When
    show([document("b")])
    await waitUntil { !viewModel.isDeleteDeferredModalShowing }

    // Then
    XCTAssertFalse(viewModel.isDeleteDeferredModalShowing)
    XCTAssertNil(viewModel.viewState.pendingDeletionDocument)
  }

  @MainActor
  func testDeferredIssuance_WhenTheDocumentAwaitingDeletionIsStillPending_ThenKeepsTheDeletionDialog() async {
    // Given
    let viewModel = makeViewModel()
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))

    // When
    show([document("a", state: .pending), document("b")])
    await waitUntil { !viewModel.viewState.documents.isEmpty }

    // Then
    XCTAssertTrue(viewModel.isDeleteDeferredModalShowing)
    XCTAssertEqual(viewModel.viewState.pendingDeletionDocument?.id, "a")
  }

  @MainActor
  func testDeleteDeferredDocument_WhenTheDeletionFails_ThenShowsTheErrorAndTryAgainDeletesTheSameDocument() async {
    // Given
    let loads = recordLoads()
    let viewModel = makeShownViewModel()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    stub(interactor) { mock in
      when(mock.deleteDeferredDocument(with: any()))
        .thenReturn(.failure(WalletCoreError.unableFetchDocument), .success)
    }
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))

    // When
    viewModel.deleteDeferredDocument()
    await waitUntil { viewModel.viewState.error != nil }

    // Then
    XCTAssertFalse(viewModel.viewState.isLoading)
    XCTAssertEqual(viewModel.viewState.deletingDocumentIds, [])
    XCTAssertEqual(
      viewModel.viewState.error?.description,
      .custom(WalletCoreError.unableFetchDocument.errorMessage)
    )

    // When
    viewModel.viewState.error?.action?()
    await waitUntil { loads.entries.count == 2 }

    // Then
    XCTAssertNil(viewModel.viewState.error)
    verify(interactor, times(2)).deleteDeferredDocument(with: "a")
    verify(interactor, times(2)).fetchDocuments(shouldRefreshCounters: any())
  }

  /// 1. The user deletes a document, and the deletion takes a moment.
  /// 2. A refresh of the list ends before it.
  ///
  /// Expected result: the list stays marked as loading until the deletion has ended and the list was read again.
  @MainActor
  func testDeleteDeferredDocument_WhenARefreshEndsFirst_ThenTheListStaysMarkedAsLoading() async {
    // Given
    let deletion = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(deletion: deletion)
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))
    viewModel.deleteDeferredDocument()
    await deletion.waitUntilReached()

    // When
    heldInteractor.filterResults.yield(.filterApplyResult([.Government: [document("a", state: .pending)]], [], true))
    await waitUntil { !viewModel.viewState.documents.isEmpty }

    // Then
    XCTAssertFalse(viewModel.viewState.documents.isEmpty)
    XCTAssertTrue(viewModel.viewState.isLoading)

    // When
    await deletion.end()
    await waitUntil { viewModel.viewState.deletingDocumentIds.isEmpty }
    heldInteractor.filterResults.yield(.filterApplyResult([:], [], true))
    await waitUntil { !viewModel.viewState.isLoading }
    try? await Task.sleep(seconds: 0.2)

    // Then
    let shownLists = await heldInteractor.shownLists
    XCTAssertEqual(shownLists.count, 2)
    XCTAssertFalse(viewModel.viewState.isLoading)
    XCTAssertEqual(viewModel.viewState.deletingDocumentIds, [])
  }

  /// The document is gone from the list while its deletion still waits, for example for the registrations.
  @MainActor
  func testDeleteDeferredDocument_WhenTheDocumentLeavesTheListFirst_ThenTheListIsNoLongerLoading() async {
    // Given
    let deletion = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(deletion: deletion)
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))
    viewModel.deleteDeferredDocument()
    await deletion.waitUntilReached()

    // When
    heldInteractor.filterResults.yield(.filterApplyResult([.Government: [document("b")]], [], true))
    await waitUntil { !viewModel.viewState.isLoading }

    // Then
    XCTAssertFalse(viewModel.viewState.isLoading)
    await deletion.end()
  }

  /// 1. The user deletes a document and opens another tab before the deletion ends.
  /// 2. The deletion ends.
  ///
  /// Expected result: the hidden tab doesn't read its list, which it does anyway once it is shown again.
  @MainActor
  func testDeleteDeferredDocument_WhenTheTabIsHiddenBeforeItEnds_ThenTheTabStaysPaused() async {
    // Given
    let deletion = HeldCall()
    let viewModel = makeViewModel(interactor: StubDocumentTabInteractor(deletion: deletion))
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))
    viewModel.deleteDeferredDocument()
    await deletion.waitUntilReached()

    // When
    viewModel.onDisappear()
    await deletion.end()
    await waitUntil { viewModel.viewState.deletingDocumentIds.isEmpty }
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(viewModel.viewState.deletingDocumentIds, [])
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabNotActivePaused)
  }

  /// The list is read when the user returns, not while the app is away.
  @MainActor
  func testDeleteDeferredDocument_WhenTheAppIsInTheBackground_ThenTheListIsReadOnReturn() async {
    // Given
    let deletion = HeldCall()
    let heldInteractor = StubDocumentTabInteractor(deletion: deletion)
    let viewModel = makeViewModel(interactor: heldInteractor)
    viewModel.onAppear()
    await waitUntil { viewModel.viewState.lifecycle == .active }
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))
    viewModel.deleteDeferredDocument()
    await deletion.waitUntilReached()

    // When
    viewModel.setPhase(with: .background)
    await deletion.end()
    await waitUntil { viewModel.viewState.deletingDocumentIds.isEmpty }
    try? await Task.sleep(seconds: 0.2)

    // Then
    let listsInTheBackground = await heldInteractor.shownLists
    XCTAssertEqual(listsInTheBackground.count, 1)
    XCTAssertEqual(viewModel.viewState.lifecycle, .tabActivePaused)

    // When
    viewModel.setPhase(with: .active)
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    let listsOnReturn = await heldInteractor.shownLists
    XCTAssertEqual(listsOnReturn.count, 2)
  }

  @MainActor
  func testOnFiltersChanged_WhenTheTabIsHidden_ThenTheToolbarIsLeftToTheOtherTab() async {
    // Given
    var titles: [LocalizableStringKey] = []
    let viewModel = makeViewModel { titles.append($0) }
    viewModel.onAppear()
    show([document("a")])
    await waitUntil { !viewModel.viewState.documents.isEmpty }
    let titlesWhileShown = titles

    // When
    viewModel.onDisappear()
    show([])
    await waitUntil { viewModel.viewState.documents[.Government]?.isEmpty == true }

    // Then
    XCTAssertEqual(titlesWhileShown, [.documents, .documents])
    XCTAssertEqual(titles, titlesWhileShown)
  }

  @MainActor
  func testOnDeleteDeferredDocument_WhenItIsBeingDeleted_ThenTheUserIsNotAskedAgain() async {
    // Given
    let deletion = HeldCall()
    let viewModel = makeViewModel(interactor: StubDocumentTabInteractor(deletion: deletion))
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))
    viewModel.deleteDeferredDocument()
    await deletion.waitUntilReached()

    // When
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))

    // Then
    XCTAssertFalse(viewModel.isDeleteDeferredModalShowing)

    // When
    viewModel.onDeleteDeferredDocument(with: document("b", state: .pending))

    // Then
    XCTAssertTrue(viewModel.isDeleteDeferredModalShowing)
    await deletion.end()
  }

  @MainActor
  func testDeleteDeferredDocument_WhenTheErrorIsClosed_ThenTheListIsReadAgain() async {
    // Given
    let viewModel = makeViewModel()
    stub(interactor) { mock in
      when(mock.deleteDeferredDocument(with: any())).thenReturn(.failure(WalletCoreError.unableFetchDocument))
    }
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))
    viewModel.deleteDeferredDocument()
    await waitUntil { viewModel.viewState.error != nil }

    // When
    viewModel.viewState.error?.cancelAction()
    await waitUntil { viewModel.viewState.lifecycle == .active }

    // Then
    XCTAssertNil(viewModel.viewState.error)
    verify(interactor, times(1)).deleteDeferredDocument(with: any())
    verify(interactor, times(1)).fetchDocuments(shouldRefreshCounters: any())
  }

  @MainActor
  func testOnDisappear_WhenADeletionErrorIsShown_ThenItIsGoneOnReturn() async {
    // Given
    let viewModel = makeViewModel()
    stub(interactor) { mock in
      when(mock.deleteDeferredDocument(with: any())).thenReturn(.failure(WalletCoreError.unableFetchDocument))
    }
    viewModel.onDeleteDeferredDocument(with: document("a", state: .pending))
    viewModel.deleteDeferredDocument()
    await waitUntil { viewModel.viewState.error != nil }

    // When
    viewModel.onDisappear()

    // Then
    XCTAssertNil(viewModel.viewState.error)
  }

  @MainActor
  func testDeinit_WhenADeletionErrorIsShown_ThenTheTabDoesNotStayInMemory() async {
    // Given
    stub(interactor) { mock in
      when(mock.deleteDeferredDocument(with: any())).thenReturn(.failure(WalletCoreError.unableFetchDocument))
    }
    var viewModel: DocumentTabViewModel<MockRouterHost>? = makeViewModel()
    viewModel?.onDeleteDeferredDocument(with: document("a", state: .pending))
    viewModel?.deleteDeferredDocument()
    await waitUntil { viewModel?.viewState.error != nil }
    XCTAssertNotNil(viewModel?.viewState.error)
    weak let releasedViewModel = viewModel

    // When
    viewModel = nil
    await waitUntil { releasedViewModel == nil }

    // Then
    XCTAssertNil(releasedViewModel)
  }

  @MainActor
  func testDeinit_WhenTheTabIsGone_ThenNeitherItNorItsInteractorStaysInMemory() async {
    // Given
    var tabInteractor: DocumentTabInteractorImpl? = DocumentTabInteractorImpl(
      walletKitController: MockWalletKitController(),
      prefsController: MockPrefsController(),
      filterValidator: FilterValidatorImpl(),
      configLogic: MockConfigLogic()
    )
    var viewModel = tabInteractor.map {
      DocumentTabViewModel(router: MockRouterHost(), interactor: $0, onUpdateToolbar: { _, _ in })
    }
    weak let releasedInteractor = tabInteractor
    weak let releasedViewModel = viewModel
    try? await Task.sleep(seconds: 0.1)

    // When
    tabInteractor = nil
    viewModel = nil
    await waitUntil { releasedInteractor == nil }

    // Then
    XCTAssertNil(viewModel)
    XCTAssertNil(releasedViewModel)
    XCTAssertNil(releasedInteractor)
  }
}

private extension TestDocumentTabViewModel {

  @MainActor
  func makeViewModel(
    interactor: DocumentTabInteractor? = nil,
    onTitle: @escaping (LocalizableStringKey) -> Void = { _ in }
  ) -> DocumentTabViewModel<MockRouterHost> {
    DocumentTabViewModel(
      router: MockRouterHost(),
      interactor: interactor ?? self.interactor,
      onUpdateToolbar: { _, title in onTitle(title) }
    )
  }

  /// A list whose only document has the given name.
  func list(_ name: String) -> FilterableList {
    FilterableList(
      items: [
        FilterableItem(
          payload: document(name),
          attributes: DocumentFilterableAttributes(sortingKey: name, searchTags: [], issuerId: "", issuerName: "")
        )
      ]
    )
  }

  /// A view model whose tab is on screen, as issued documents are pointed out only then.
  @MainActor
  func makeShownViewModel() -> DocumentTabViewModel<MockRouterHost> {
    let viewModel = makeViewModel()
    viewModel.onAppear()
    return viewModel
  }

  func show(_ documents: [DocumentTabUIModel]) {
    filterResults.yield(.filterApplyResult([.Government: documents], [], true))
  }

  /// Applying the filters is the last thing a load asks for.
  func recordLoads() -> RecordingCallLog {
    let loads = RecordingCallLog()
    stub(interactor) { mock in
      when(mock.applyFilters()).then { loads.record("applyFilters") }
    }
    return loads
  }

  func stubUnseen(_ ids: Set<String>) {
    stub(interactor) { mock in
      when(mock.markIssuedDocumentsSeen(any())).then { $0.intersection(ids) }
    }
  }

  func document(_ id: String, state: DocumentTabUIModel.Value.State = .issued) -> DocumentTabUIModel {
    DocumentTabUIModel(
      id: id,
      value: .init(
        id: id, heading: "Issuer", title: "Doc \(id)", createdAt: Date(),
        expiresAt: "", hasExpired: false, state: state,
        image: .none, documentCategory: .Government
      ),
      listItem: .init(mainContent: .text(.custom("Doc \(id)")))
    )
  }

  @MainActor
  func waitUntil(seconds: TimeInterval = 1, _ condition: () -> Bool) async {
    for _ in 0..<Int(seconds / 0.02) where !condition() {
      try? await Task.sleep(seconds: 0.02)
    }
  }
}

/// Holds its loads, in their order, its deletion, its filtering and its reverting. Records its calls, and the lists
/// that reach the filters.
private actor StubDocumentTabInteractor: DocumentTabInteractor {

  let filterResults: AsyncStream<DocumentFiltersPartialState>.Continuation

  let calls = RecordingCallLog()

  private(set) var shownLists: [FilterableList] = []

  private let filterStates: AsyncStream<DocumentFiltersPartialState>
  private let deletion: HeldCall?
  private let filtering: HeldCall?
  private let reverting: HeldCall?
  private var loads: [(call: HeldCall, list: FilterableList)]

  init(
    loads: [(call: HeldCall, list: FilterableList)] = [],
    deletion: HeldCall? = nil,
    filtering: HeldCall? = nil,
    reverting: HeldCall? = nil
  ) {
    let (stream, continuation) = AsyncStream.makeStream(of: DocumentFiltersPartialState.self)
    self.filterStates = stream
    self.filterResults = continuation
    self.deletion = deletion
    self.filtering = filtering
    self.reverting = reverting
    self.loads = loads
  }

  func fetchDocuments(shouldRefreshCounters: Bool) async -> FilterableList {
    calls.record("fetchDocuments")
    guard !loads.isEmpty else { return FilterableList(items: []) }
    let load = loads.removeFirst()
    await load.call.hold()
    return load.list
  }

  func deleteDeferredDocument(with id: String) async -> DeleteDeferredPartialState {
    await deletion?.hold()
    return .success
  }

  func initializeFilters(filterableList: FilterableList) async {
    shownLists.append(filterableList)
  }

  func onFilterChangeState() async -> AsyncStream<DocumentFiltersPartialState> {
    filterStates
  }

  func markIssuedDocumentsSeen(_ ids: Set<String>) async -> Set<String> {
    []
  }

  func addDynamicFilters(documents: FilterableList, filters: Filters) async -> Filters {
    filters
  }

  func applyFilters() async {
    calls.record("applyFilters")
    await filtering?.hold()
  }

  func revertFilters() async {
    calls.record("revertFilters")
    await reverting?.hold()
  }

  func applySearch(query: String) async {}
  func updateFilters(sectionID: String, filterID: String) async {}
}
