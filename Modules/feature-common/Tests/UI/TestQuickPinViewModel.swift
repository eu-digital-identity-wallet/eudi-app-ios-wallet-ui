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
import logic_business
import logic_authentication
@testable import feature_common
@testable import feature_test
@testable import logic_test

final class TestQuickPinViewModel: EudiTest {

  private var router: MockRouterHost!
  private var interactor: MockQuickPinInteractor!

  override func setUp() {
    super.setUp()
    router = MockRouterHost()
    interactor = MockQuickPinInteractor()
    stub(interactor) { mock in
      when(mock.getDeviceLockState()).thenReturn(.secure)
      when(mock.checkNewPin(any())).thenReturn(.success)
      when(mock.maxFailedPinAttempts.get).thenReturn(3)
    }
  }

  override func tearDown() {
    router = nil
    interactor = nil
    super.tearDown()
  }

  @MainActor
  func testPinCreation_WhenThePinIsSet_ThenUnlocksTheSessionBeforeTheSuccessScreen() async throws {
    // Given
    let unlocked = RecordingFlag()
    let shown = expectation(description: "success screen after the unlock")
    stub(interactor) { mock in
      when(mock.setPin(newPin: any())).thenReturn(.success)
      when(mock.unlockSession()).then { unlocked.set() }
    }
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in
        if unlocked.isSet { shown.fulfill() }
      }
    }
    let viewModel = makeViewModel(flow: .setWithoutActivation)

    // When
    try await enterTwice("135792", in: viewModel)

    // Then
    await fulfillment(of: [shown], timeout: 3)
  }

  @MainActor
  func testPinCreation_WhenSettingThePinFails_ThenDoesNotUnlock() async throws {
    // Given
    let pinSet = expectation(description: "PIN set")
    let unlocked = expectation(description: "session unlocked or success screen shown")
    unlocked.isInverted = true
    unlocked.assertForOverFulfill = false
    stub(interactor) { mock in
      when(mock.setPin(newPin: any())).then { _ in
        pinSet.fulfill()
        return .failure(RuntimeError.genericError)
      }
      when(mock.unlockSession()).then { unlocked.fulfill() }
    }
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in unlocked.fulfill() }
    }
    let viewModel = makeViewModel(flow: .setWithoutActivation)

    // When
    try await enterTwice("135792", in: viewModel)

    // Then
    await fulfillment(of: [pinSet], timeout: 3)
    await fulfillment(of: [unlocked], timeout: 0.5)
  }

  @MainActor
  func testPinChange_WhenTheNewPinIsSet_ThenStoresItWithoutThePasscodeCheckAndDoesNotUnlock() async throws {
    // Given
    let shown = expectation(description: "success screen")
    stub(interactor) { mock in
      when(mock.isPinValid(pin: any())).thenReturn(.success)
      when(mock.updatePin(newPin: any())).thenReturn(.success)
    }
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in shown.fulfill() }
    }
    let viewModel = makeViewModel(flow: .update)

    // When
    try await enter("135792", in: viewModel)
    try await enterTwice("246813", in: viewModel)

    await fulfillment(of: [shown], timeout: 3)

    // Then
    verify(interactor).updatePin(newPin: "246813")
    verify(interactor, never()).setPin(newPin: any())
    verify(interactor, never()).unlockSession()
  }

  @MainActor
  func testPinChange_WhenTheCurrentPinIsRefused_ThenShowsTheErrorAndAsksAgain() async throws {
    // Given
    let error = KeyChainError.writeFailed(status: errSecDiskFull)
    stub(interactor) { mock in
      when(mock.isPinValid(pin: any())).thenReturn(.failure(error))
    }
    let viewModel = makeViewModel(flow: .update)

    // When
    try await enter("135792", in: viewModel)

    // Then
    XCTAssertEqual(viewModel.viewState.pinError, .custom(error.errorMessage))
    XCTAssertFalse(viewModel.viewState.isLockedOut)
    XCTAssertEqual(viewModel.uiPinInputField, "")
    guard case .validate = viewModel.viewState.step else {
      return XCTFail("Moved past the current PIN")
    }
  }

  @MainActor
  func testPinChange_WhenTheLastAttemptAllowedIsWrong_ThenTheLockoutStarts() async throws {
    // Given
    stub(interactor) { mock in
      when(mock.isPinValid(pin: any())).thenReturn(.lockedOut(remaining: 30))
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 30, total: 30))
    }
    let viewModel = makeViewModel(flow: .update)

    // When
    try await enter("135792", in: viewModel)

    // Then
    XCTAssertTrue(viewModel.viewState.isLockedOut)
    XCTAssertEqual(viewModel.viewState.lockoutMessage, .quickPinLockedOut(["3", "00:30"]))
    XCTAssertNil(viewModel.viewState.pinError)
    XCTAssertEqual(viewModel.uiPinInputField, "")
    guard case .validate = viewModel.viewState.step else {
      return XCTFail("Moved past the current PIN")
    }
  }

  @MainActor
  func testInitialize_WhenALockoutIsRunning_ThenTheCurrentPinIsNotChecked() async throws {
    // Given
    stub(interactor) { mock in
      when(mock.isPinValid(pin: any())).thenReturn(.success)
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 90, total: 90))
    }
    let viewModel = makeViewModel(flow: .update)
    await viewModel.initialize()

    // When
    try await enter("135792", in: viewModel)

    // Then
    XCTAssertTrue(viewModel.viewState.isLockedOut)
    verify(interactor, never()).isPinValid(pin: any())
    guard case .validate = viewModel.viewState.step else {
      return XCTFail("Moved past the current PIN")
    }
  }

  @MainActor
  func testDeinit_WhenALockoutIsRunning_ThenTheScreenDoesNotStayInMemory() async {
    // Given
    stub(interactor) { mock in
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 30, total: 30))
    }
    var viewModel: QuickPinViewModel<MockRouterHost>? = makeViewModel(flow: .update)
    weak let releasedViewModel = viewModel
    await viewModel?.initialize()
    XCTAssertNotNil(viewModel?.viewState.lockoutMessage)

    // When
    viewModel = nil
    for _ in 0..<50 where releasedViewModel != nil {
      try? await Task.sleep(seconds: 0.02)
    }

    // Then
    XCTAssertNil(releasedViewModel)
  }

  @MainActor
  func testInitialize_WhenALockoutIsRunning_ThenTheRemainingTimeRunsDown() async {
    // Given
    stub(interactor) { mock in
      when(mock.getPinLockoutState())
        .thenReturn(.active(remaining: 30, total: 30), .active(remaining: 29, total: 30))
    }
    let viewModel = makeViewModel(flow: .update)

    // When
    await viewModel.initialize()

    // Then
    XCTAssertEqual(viewModel.viewState.lockoutMessage, .quickPinLockedOut(["3", "00:30"]))

    // When
    let ticked = expectation(description: "time shown")
    withObservationTracking { _ = viewModel.viewState.lockoutMessage } onChange: { ticked.fulfill() }
    await fulfillment(of: [ticked], timeout: 5)

    // Then
    XCTAssertEqual(viewModel.viewState.lockoutMessage, .quickPinLockedOut(["3", "00:29"]))
    XCTAssertTrue(viewModel.viewState.isLockedOut)
  }

  @MainActor
  func testInitialize_WhenALockoutIsRunning_ThenAnEarlierErrorIsGone() async throws {
    // Given
    stub(interactor) { mock in
      when(mock.isPinValid(pin: any())).thenReturn(.failure(KeyChainError.writeFailed(status: errSecDiskFull)))
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 30, total: 30))
    }
    let viewModel = makeViewModel(flow: .update)
    try await enter("135792", in: viewModel)
    XCTAssertNotNil(viewModel.viewState.pinError)

    // When
    await viewModel.initialize()

    // Then
    XCTAssertTrue(viewModel.viewState.isLockedOut)
    XCTAssertNil(viewModel.viewState.pinError)
  }

  @MainActor
  func testInitialize_WhenALockoutIsRunning_ThenTheTypedDigitsAreGone() async {
    // Given
    stub(interactor) { mock in
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 30, total: 30))
    }
    let viewModel = makeViewModel(flow: .update)
    viewModel.uiPinInputField = "13"

    // When
    await viewModel.initialize()

    // Then
    XCTAssertTrue(viewModel.viewState.isLockedOut)
    XCTAssertEqual(viewModel.uiPinInputField, "")
  }

  @MainActor
  func testInitialize_WhenTheLockoutEnds_ThenTheCurrentPinIsCheckedAgain() async throws {
    // Given
    stub(interactor) { mock in
      when(mock.isPinValid(pin: any())).thenReturn(.success)
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 1, total: 30), .idle)
    }
    let viewModel = makeViewModel(flow: .update)
    await viewModel.initialize()
    let ended = expectation(description: "lockout ended")
    withObservationTracking { _ = viewModel.viewState.isLockedOut } onChange: { ended.fulfill() }
    await fulfillment(of: [ended], timeout: 5)

    // When
    try await enter("135792", in: viewModel)

    // Then
    XCTAssertFalse(viewModel.viewState.isLockedOut)
    guard case .firstInput = viewModel.viewState.step else {
      return XCTFail("The current PIN was not accepted")
    }
  }

  @MainActor
  func testPinCreation_WhenTheTwoEntriesDiffer_ThenAsksForTheSecondAgainAndSetsNoPin() async throws {
    // Given
    let viewModel = makeViewModel(flow: .setWithoutActivation)

    // When
    try await enter("135792", in: viewModel)
    try await enter("246813", in: viewModel)

    // Then
    XCTAssertEqual(viewModel.viewState.pinError, .quickPinDoNotMatch)
    XCTAssertEqual(viewModel.uiPinInputField, "")
    verify(interactor, never()).setPin(newPin: any())
    verify(router, never()).push(with: any())
    guard case .retryInput("135792") = viewModel.viewState.step else {
      return XCTFail("Expected the second entry again, got \(viewModel.viewState.step)")
    }
  }

  @MainActor
  func testSetPhase_WhenAPasscodeWasSetInTheDeviceSettings_ThenTheNoticeGoesAndEntryIsAllowed() async {
    // Given
    stub(interactor) { mock in
      when(mock.getDeviceLockState()).thenReturn(.required)
    }
    let viewModel = makeViewModel(flow: .setWithoutActivation)

    // When
    await viewModel.initialize()

    // Then
    XCTAssertTrue(viewModel.viewState.isDeviceLockRequired)

    stub(interactor) { mock in
      when(mock.getDeviceLockState()).thenReturn(.secure)
    }
    await viewModel.setPhase(with: .active)

    XCTAssertNil(viewModel.viewState.deviceLockNotice)
    XCTAssertFalse(viewModel.viewState.isDeviceLockRequired)
  }

  @MainActor
  func testPinCreation_WhenThePinIsEasyToGuess_ThenRefusesItAtEntry() async throws {
    // Given
    stub(interactor) { mock in
      when(mock.getDeviceLockState()).thenReturn(.secure)
      when(mock.checkNewPin(any())).thenReturn(.failure(AuthenticationError.quickPinWeak))
    }
    let viewModel = makeViewModel(flow: .setWithoutActivation)

    // When
    try await enter("123456", in: viewModel)

    // Then
    XCTAssertEqual(viewModel.viewState.pinError, .custom(AuthenticationError.quickPinWeak.errorMessage))
    guard case .firstInput = viewModel.viewState.step else {
      return XCTFail("Moved past the first entry")
    }
  }

  @MainActor
  func testPinCreation_WhenAPasscodeIsRequiredAndMissing_ThenAcceptsNoPin() async throws {
    // Given
    stub(interactor) { mock in
      when(mock.getDeviceLockState()).thenReturn(.required)
    }
    let viewModel = makeViewModel(flow: .setWithoutActivation)
    await viewModel.initialize()

    // When
    try await enter("135792", in: viewModel)

    // Then
    XCTAssertEqual(viewModel.viewState.deviceLockNotice, .quickPinDeviceLockRequiredWarning)
    verify(interactor, never()).checkNewPin(any())
    guard case .firstInput = viewModel.viewState.step else {
      return XCTFail("Moved past the first entry")
    }
  }
}

private extension TestQuickPinViewModel {

  @MainActor
  func enterTwice(_ pin: String, in viewModel: QuickPinViewModel<MockRouterHost>) async throws {
    try await enter(pin, in: viewModel)
    try await enter(pin, in: viewModel)
  }

  /// Waits past two 250 ms debounce windows: the entry's, and the one for the empty field the view model
  /// sets after it, so that the same PIN entered again is not dropped as a duplicate.
  @MainActor
  func enter(_ pin: String, in viewModel: QuickPinViewModel<MockRouterHost>) async throws {
    viewModel.uiPinInputField = pin
    try await Task.sleep(seconds: 0.8)
  }

  @MainActor
  func makeViewModel(flow: QuickPinUiConfig.Flow) -> QuickPinViewModel<MockRouterHost> {
    QuickPinViewModel(router: router, interactor: interactor, config: QuickPinUiConfig(flow: flow))
  }
}
