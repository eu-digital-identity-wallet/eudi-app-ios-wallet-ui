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
@testable import logic_ui
@testable import feature_startup
@testable import logic_test
@testable import feature_test

final class TestStartupViewModel: EudiTest {

  @MainActor
  func testInitialize_WhenTheRecordsCannotBeOpened_ThenAsksTheUserAndDeletesNothing() async {
    // Given
    let fixture = makeFixture(states: [.recordsUnavailable])

    // When
    await fixture.viewModel.initialize()

    // Then
    XCTAssertTrue(fixture.viewModel.isRecordsUnavailableAlertShowing)
    XCTAssertFalse(fixture.viewModel.isSetupErrorAlertShowing)
    verify(fixture.interactor, never()).deleteUnreadableRecords()
    verify(fixture.router, never()).push(with: any())
  }

  @MainActor
  func testOnDeleteUnreadableRecords_WhenTheUserAgrees_ThenDeletesThemAndStartsAgain() async {
    // Given
    let fixture = makeFixture(states: [.recordsUnavailable, .success(.featureDashboardModule(.dashboard))])
    await fixture.viewModel.initialize()

    // When
    fixture.viewModel.onDeleteUnreadableRecords()
    await fulfillment(of: [fixture.pushed], timeout: 5)

    // Then
    verify(fixture.interactor).deleteUnreadableRecords()
    verify(fixture.router).push(with: any())
  }

  @MainActor
  func testOnRetry_WhenTheRecordsOpenAfterAll_ThenStartsAgainAndDeletesNothing() async {
    // Given
    let fixture = makeFixture(states: [.recordsUnavailable, .success(.featureDashboardModule(.dashboard))])
    await fixture.viewModel.initialize()

    // When
    fixture.viewModel.onRetry()
    await fulfillment(of: [fixture.pushed], timeout: 5)

    // Then
    verify(fixture.interactor, never()).deleteUnreadableRecords()
    verify(fixture.router).push(with: any())
  }
}

private extension TestStartupViewModel {

  /// `states` are the results of the start-up, one for each time it runs.
  @MainActor
  func makeFixture(states: [StartupPartialState]) -> Fixture {
    let router = MockRouterHost()
    let interactor = MockStartupInteractor()
    let pushed = XCTestExpectation(description: "The start-up goes on")
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in pushed.fulfill() }
    }
    stub(interactor) { mock in
      when(mock.initialize(with: any())).thenReturn(inOrder: states)
      when(mock.deleteUnreadableRecords()).thenDoNothing()
    }
    let viewModel = StartupViewModel(router: router, interactor: interactor, splashDuration: .zero)
    return Fixture(viewModel: viewModel, router: router, interactor: interactor, pushed: pushed)
  }

  struct Fixture {
    let viewModel: StartupViewModel<MockRouterHost>
    let router: MockRouterHost
    let interactor: MockStartupInteractor
    let pushed: XCTestExpectation
  }
}
