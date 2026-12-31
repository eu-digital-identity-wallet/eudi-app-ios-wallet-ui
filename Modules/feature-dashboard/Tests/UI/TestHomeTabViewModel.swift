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
@testable import logic_ui
@testable import logic_resources
@testable import logic_business
@testable import feature_dashboard
@testable import logic_test
@testable import feature_test

final class TestHomeTabViewModel: EudiTest {

  private var interactor: MockHomeTabInteractor!

  override func setUp() {
    super.setUp()
    interactor = MockHomeTabInteractor()
  }

  override func tearDown() {
    interactor = nil
    super.tearDown()
  }

  @MainActor
  func testOnCreate_WhenTheUserHasOpenedAnotherTab_ThenTheToolbarIsLeftToIt() async {
    // Given
    let username = HeldCall()
    var titles: [LocalizableStringKey] = []
    let viewModel = HomeTabViewModel(
      router: MockRouterHost(),
      interactor: StubHomeTabInteractor(username: username),
      onUpdateToolbar: { titles.append($1) }
    )
    let creation = Task { await viewModel.onCreate() }
    await username.waitUntilReached()

    // When
    creation.cancel()
    await username.end()
    await creation.value

    // Then
    XCTAssertEqual(titles, [])

    // When
    await viewModel.onCreate()

    // Then
    XCTAssertEqual(titles, [.home])
  }

  @MainActor
  func testOnShare_WhenBluetoothCannotBeUsed_ThenAlwaysTellsTheUser() async {
    for availability in [Reachability.BleAvailibity.noPermission, .disabled, .unavailable] {
      // Given
      stub(interactor) { mock in
        when(mock.getBleAvailability()).thenReturn(availability)
      }
      let viewModel = HomeTabViewModel(router: MockRouterHost(), interactor: interactor, onUpdateToolbar: { _, _ in })

      // When
      viewModel.onShare()
      await waitUntil { viewModel.isBleModalShowing }

      // Then
      XCTAssertTrue(viewModel.isBleModalShowing, "\(availability)")
    }
    verify(interactor, never()).getWalletKitController()
  }

  @MainActor
  func testOnShare_WhenPressedAgainBeforeTheAnswer_ThenBluetoothIsReadOnce() async {
    // Given
    stub(interactor) { mock in
      when(mock.getBleAvailability()).thenReturn(.disabled)
    }
    let viewModel = HomeTabViewModel(router: MockRouterHost(), interactor: interactor, onUpdateToolbar: { _, _ in })

    // When
    viewModel.onShare()
    viewModel.onShare()
    await waitUntil { viewModel.isBleModalShowing }

    // Then
    XCTAssertTrue(viewModel.isBleModalShowing)
    verify(interactor, times(1)).getBleAvailability()

    // When
    viewModel.toggleBleModal()
    viewModel.onShare()
    await waitUntil { viewModel.isBleModalShowing }

    // Then
    XCTAssertTrue(viewModel.isBleModalShowing)
    verify(interactor, times(2)).getBleAvailability()
  }
}

private extension TestHomeTabViewModel {

  @MainActor
  func waitUntil(seconds: TimeInterval = 1, _ condition: () -> Bool) async {
    for _ in 0..<Int(seconds / 0.02) where !condition() {
      try? await Task.sleep(seconds: 0.02)
    }
  }
}

/// Holds the user name.
private actor StubHomeTabInteractor: HomeTabInteractor {

  private let username: HeldCall

  init(username: HeldCall) {
    self.username = username
  }

  func fetchUsername() async -> String {
    await username.hold()
    return ""
  }

  func getWalletKitController() async -> WalletKitController {
    MockWalletKitController()
  }

  func getBleAvailability() async -> Reachability.BleAvailibity {
    .available
  }

  func openBleSettings() async {}
}
