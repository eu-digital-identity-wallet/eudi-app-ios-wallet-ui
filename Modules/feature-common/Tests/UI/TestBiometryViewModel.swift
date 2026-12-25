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

final class TestBiometryViewModel: EudiTest {

  private var router: MockRouterHost!
  private var interactor: MockBiometryInteractor!

  override func setUp() {
    super.setUp()
    router = MockRouterHost()
    interactor = MockBiometryInteractor()
    stub(interactor) { mock in
      when(mock.isPinValid(with: any())).thenReturn(.success)
      when(mock.authenticate()).thenReturn(.authenticated)
      when(mock.resetPinThrottle()).thenDoNothing()
      when(mock.getBiometricsImage()).thenReturn(nil)
      when(mock.isBiometryEnabled()).thenReturn(true)
      when(mock.getPinLockoutState()).thenReturn(.idle)
      when(mock.getDeviceLockState()).thenReturn(.secure)
      when(mock.maxFailedPinAttempts.get).thenReturn(3)
    }
  }

  override func tearDown() {
    router = nil
    interactor = nil
    super.tearDown()
  }

  @MainActor
  func testPinEntry_WhenLoginSucceeds_ThenUnlocksTheSessionBeforeTheWalletOpens() async {
    // Given
    let order = expectUnlockBeforeNavigation()
    let viewModel = makeViewModel(isPreAuthorization: true)

    // When
    viewModel.uiPinInputField = "135792"

    await fulfillment(of: [order], timeout: 2)

    // Then
    verify(interactor).unlockSession()
  }

  @MainActor
  func testOnBiometry_WhenLoginSucceeds_ThenUnlocksTheSessionBeforeTheWalletOpens() async {
    // Given
    let order = expectUnlockBeforeNavigation()
    let viewModel = makeViewModel(isPreAuthorization: true)

    // When
    viewModel.onBiometry()

    await fulfillment(of: [order], timeout: 2)

    // Then
    verify(interactor).unlockSession()
  }

  @MainActor
  func testOnBiometry_WhenItFails_ThenOnlyACancelledPromptShowsNoError() async {
    // Given
    let expected: [(SystemBiometryError, SystemBiometryError?)] = [
      (.biometryLockedOut, .biometryLockedOut), (.biometricError, .biometricError), (.cancelled, nil)
    ]
    for (failure, shown) in expected {
      let asked = expectation(description: "asked for \(failure)")
      stub(interactor) { mock in
        when(mock.authenticate()).then {
          asked.fulfill()
          return .failure(failure)
        }
      }
      let viewModel = makeViewModel(isPreAuthorization: true)

      // When
      viewModel.onBiometry()
      await fulfillment(of: [asked], timeout: 2)
      try? await Task.sleep(seconds: 0.05)

      // Then
      XCTAssertEqual(viewModel.biometryError, shown)
    }
    verify(interactor, never()).unlockSession()
  }

  @MainActor
  func testPinEntry_WhenAPresentationIsConfirmed_ThenDoesNotUnlockTheSession() async {
    // Given
    let continued = expectation(description: "presentation continued")
    stub(interactor) { mock in
      when(mock.unlockSession()).thenDoNothing()
    }
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in continued.fulfill() }
    }
    let viewModel = makeViewModel(isPreAuthorization: false)

    // When
    viewModel.uiPinInputField = "135792"

    await fulfillment(of: [continued], timeout: 2)

    // Then
    verify(interactor, never()).unlockSession()
  }

  @MainActor
  func testPinEntry_WhenThePinIsRefused_ThenShowsTheErrorAndDoesNotUnlock() async {
    // Given
    let error = KeyChainError.writeFailed(status: errSecDiskFull)
    stub(interactor) { mock in
      when(mock.isPinValid(with: any())).thenReturn(.failure(error))
    }
    let viewModel = makeViewModel(isPreAuthorization: true)
    let refused = expectation(description: "error shown")
    withObservationTracking { _ = viewModel.viewState.pinError } onChange: { refused.fulfill() }

    // When
    viewModel.uiPinInputField = "135792"

    await fulfillment(of: [refused], timeout: 2)

    // Then
    XCTAssertEqual(viewModel.viewState.pinError, .custom(error.errorMessage))
    XCTAssertEqual(viewModel.uiPinInputField, "")
    XCTAssertFalse(viewModel.viewState.isLockedOut)
    verify(interactor, never()).unlockSession()
    verify(router, never()).push(with: any())
  }

  @MainActor
  func testPinEntry_WhenTheLastAttemptAllowedIsWrong_ThenTheLockoutStartsAndDoesNotUnlock() async {
    // Given
    stub(interactor) { mock in
      when(mock.isPinValid(with: any())).thenReturn(.lockedOut(remaining: 30))
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 30, total: 30))
    }
    let viewModel = makeViewModel(isPreAuthorization: true)
    let lockedOut = expectation(description: "lockout shown")
    withObservationTracking { _ = viewModel.viewState.isLockedOut } onChange: { lockedOut.fulfill() }

    // When
    viewModel.uiPinInputField = "135792"

    await fulfillment(of: [lockedOut], timeout: 2)

    // Then
    XCTAssertTrue(viewModel.viewState.isLockedOut)
    XCTAssertEqual(viewModel.viewState.lockoutMessage, .quickPinLockedOut(["3", "00:30"]))
    XCTAssertNil(viewModel.viewState.pinError)
    XCTAssertEqual(viewModel.uiPinInputField, "")
    verify(interactor, never()).unlockSession()
    verify(router, never()).push(with: any())
  }

  @MainActor
  func testInitialize_WhenALockoutIsRunning_ThenNoPinIsChecked() async {
    // Given
    let checked = expectation(description: "PIN checked")
    checked.isInverted = true
    stub(interactor) { mock in
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 90, total: 90))
      when(mock.isPinValid(with: any())).then { _ in
        checked.fulfill()
        return .success
      }
    }
    let viewModel = makeViewModel(isPreAuthorization: true)

    // When
    await viewModel.initialize()
    viewModel.uiPinInputField = "135792"

    // Then
    XCTAssertTrue(viewModel.viewState.isLockedOut)
    XCTAssertEqual(viewModel.viewState.lockoutMessage, .quickPinLockedOut(["3", "01:30"]))
    await fulfillment(of: [checked], timeout: 0.5)
  }

  @MainActor
  func testInitialize_WhenALockoutIsRunning_ThenTheRemainingTimeRunsDown() async {
    // Given
    stub(interactor) { mock in
      when(mock.getPinLockoutState())
        .thenReturn(.active(remaining: 30, total: 30), .active(remaining: 29, total: 30))
    }
    let viewModel = makeViewModel(isPreAuthorization: true)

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
  func testInitialize_WhenALockoutIsRunning_ThenAnEarlierErrorIsGone() async {
    // Given
    stub(interactor) { mock in
      when(mock.isPinValid(with: any())).thenReturn(.failure(KeyChainError.writeFailed(status: errSecDiskFull)))
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 30, total: 30))
    }
    let viewModel = makeViewModel(isPreAuthorization: true)
    let refused = expectation(description: "error shown")
    withObservationTracking { _ = viewModel.viewState.pinError } onChange: { refused.fulfill() }
    viewModel.uiPinInputField = "135792"
    await fulfillment(of: [refused], timeout: 2)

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
    let viewModel = makeViewModel(isPreAuthorization: true)
    viewModel.uiPinInputField = "13"

    // When
    await viewModel.initialize()

    // Then
    XCTAssertTrue(viewModel.viewState.isLockedOut)
    XCTAssertEqual(viewModel.uiPinInputField, "")
  }

  @MainActor
  func testInitialize_WhenTheLockoutEnds_ThenThePinLogsInAgain() async {
    // Given
    let order = expectUnlockBeforeNavigation()
    stub(interactor) { mock in
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 1, total: 30), .idle)
    }
    let viewModel = makeViewModel(isPreAuthorization: true)
    await viewModel.initialize()
    let ended = expectation(description: "lockout ended")
    withObservationTracking { _ = viewModel.viewState.isLockedOut } onChange: { ended.fulfill() }
    await fulfillment(of: [ended], timeout: 5)

    // When
    viewModel.uiPinInputField = "135792"

    // Then
    await fulfillment(of: [order], timeout: 5)
    XCTAssertFalse(viewModel.viewState.isLockedOut)
    XCTAssertNil(viewModel.viewState.lockoutMessage)
  }

  @MainActor
  func testDeinit_WhenALockoutIsRunning_ThenTheScreenDoesNotStayInMemory() async {
    // Given
    stub(interactor) { mock in
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 30, total: 30))
    }
    var viewModel: BiometryViewModel<MockRouterHost>? = makeViewModel(isPreAuthorization: true)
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
  func testOnBiometry_WhenALockoutIsRunning_ThenItsSuccessEndsTheLockout() async {
    // Given
    let order = expectUnlockBeforeNavigation()
    stub(interactor) { mock in
      when(mock.getPinLockoutState()).thenReturn(.active(remaining: 30, total: 30))
    }
    let viewModel = makeViewModel(isPreAuthorization: true)
    await viewModel.initialize()

    // When
    viewModel.onBiometry()
    await fulfillment(of: [order], timeout: 5)

    // Then
    XCTAssertFalse(viewModel.viewState.isLockedOut)
    XCTAssertNil(viewModel.viewState.lockoutMessage)
    verify(interactor).resetPinThrottle()
  }

  @MainActor
  func testInitialize_WhenALoginDeviceHasNoPasscode_ThenWarnsAndThePinStillLogsIn() async {
    // Given
    let order = expectUnlockBeforeNavigation()
    stubDeviceLockState(.missing)
    let viewModel = makeViewModel(isPreAuthorization: true)

    // When
    await viewModel.initialize()
    viewModel.uiPinInputField = "135792"

    // Then
    XCTAssertEqual(viewModel.viewState.deviceLockNotice, .quickPinDeviceLockMissingWarning)
    XCTAssertFalse(viewModel.viewState.isDeviceLockRequired)
    await fulfillment(of: [order], timeout: 5)
  }

  @MainActor
  func testInitialize_WhenALoginRequiresAPasscodeAndThereIsNone_ThenRefusesThePinAndBiometrics() async {
    // Given
    let opened = expectation(description: "wallet opened")
    opened.isInverted = true
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in opened.fulfill() }
    }
    stubDeviceLockState(.required)
    let viewModel = makeViewModel(isPreAuthorization: true, shouldInitializeBiometricOnCreate: true)

    // When
    await viewModel.initialize()
    viewModel.uiPinInputField = "135792"
    viewModel.onBiometry()

    // Then
    XCTAssertEqual(viewModel.viewState.deviceLockNotice, .quickPinDeviceLockRequiredWarning)
    XCTAssertTrue(viewModel.viewState.isDeviceLockRequired)
    XCTAssertFalse(viewModel.viewState.autoBiometryInitiated)
    await fulfillment(of: [opened], timeout: 1)
    verify(interactor, never()).isPinValid(with: any())
    verify(interactor, never()).authenticate()
  }

  @MainActor
  func testSetPhase_WhenTheUserReturnsWithAPasscodeSet_ThenTheLoginOpens() async {
    // Given
    let order = expectUnlockBeforeNavigation()
    stubDeviceLockState(.required)
    let viewModel = makeViewModel(isPreAuthorization: true)
    await viewModel.initialize()

    // When
    stubDeviceLockState(.secure)
    await viewModel.setPhase(with: .active)
    viewModel.uiPinInputField = "135792"

    // Then
    XCTAssertNil(viewModel.viewState.deviceLockNotice)
    await fulfillment(of: [order], timeout: 5)
  }

  @MainActor
  func testInitialize_WhenAConfirmationRuns_ThenThePasscodeIsNotChecked() async {
    // Given
    let continued = expectation(description: "presentation continued")
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in continued.fulfill() }
    }
    stubDeviceLockState(.required)
    let viewModel = makeViewModel(isPreAuthorization: false)

    // When
    await viewModel.initialize()
    await viewModel.setPhase(with: .active)
    viewModel.uiPinInputField = "135792"

    await fulfillment(of: [continued], timeout: 5)

    // Then
    XCTAssertNil(viewModel.viewState.deviceLockNotice)
    verify(interactor, never()).getDeviceLockState()
  }

  @MainActor
  func testOnPop_WhenTheUserLeavesBeforeASuccessLands_ThenTheSuccessDoesNothing() async {
    // Given
    let continued = expectation(description: "flow continued")
    continued.isInverted = true
    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
      when(mock.push(with: any())).then { _ in continued.fulfill() }
    }
    let viewModel = makeViewModel(isPreAuthorization: false, navigationBackType: .pop)

    // When
    viewModel.onPop()
    viewModel.uiPinInputField = "135792"

    await fulfillment(of: [continued], timeout: 1)

    // Then
    verify(router).pop()
  }

  @MainActor
  func testPinEntry_WhenABiometricAlsoSucceedsOnAScreenWithBack_ThenTheFlowContinuesOnce() async {
    // Given
    let continued = expectation(description: "flow continued")
    continued.assertForOverFulfill = false
    let continuedAgain = expectation(description: "flow continued again")
    continuedAgain.expectedFulfillmentCount = 2
    continuedAgain.isInverted = true
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in
        continued.fulfill()
        continuedAgain.fulfill()
      }
    }
    let viewModel = makeViewModel(isPreAuthorization: false, navigationBackType: .pop)

    // When
    viewModel.uiPinInputField = "135792"
    viewModel.onBiometry()

    // Then
    await fulfillment(of: [continued], timeout: 5)
    await fulfillment(of: [continuedAgain], timeout: 0.5)
  }

  @MainActor
  func testOnPop_WhenASuccessHasEndedTheScreen_ThenBackDoesNothing() async {
    // Given
    let continued = expectation(description: "flow continued")
    stub(router) { mock in
      when(mock.pop()).thenDoNothing()
      when(mock.push(with: any())).then { _ in continued.fulfill() }
    }
    let viewModel = makeViewModel(isPreAuthorization: false, navigationBackType: .pop)

    // When
    viewModel.uiPinInputField = "135792"
    await fulfillment(of: [continued], timeout: 5)
    viewModel.onPop()

    // Then
    verify(router, never()).pop()
  }

  @MainActor
  func testOnBiometry_WhenALoginSucceedsAgain_ThenTheWalletOpensAgain() async {
    // Given
    let opened = expectation(description: "wallet opened twice")
    opened.expectedFulfillmentCount = 2
    stub(interactor) { mock in
      when(mock.unlockSession()).thenDoNothing()
    }
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in opened.fulfill() }
    }
    let viewModel = makeViewModel(isPreAuthorization: true)

    // When
    viewModel.onBiometry()
    viewModel.onBiometry()

    // Then
    await fulfillment(of: [opened], timeout: 5)
  }

  @MainActor
  func testSetPhase_WhenASuccessLandedWhileInactive_ThenItsNavigationRunsOnceOnReturn() async {
    // Given
    let continued = expectation(description: "flow continued")
    continued.assertForOverFulfill = false
    let continuedAgain = expectation(description: "flow continued again")
    continuedAgain.expectedFulfillmentCount = 2
    continuedAgain.isInverted = true
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in
        continued.fulfill()
        continuedAgain.fulfill()
      }
    }
    let viewModel = makeViewModel(isPreAuthorization: false)
    await viewModel.setPhase(with: .inactive)

    // When
    viewModel.onBiometry()
    let held = expectation(description: "navigation held")
    withObservationTracking { _ = viewModel.viewState.pendingNavigation } onChange: { held.fulfill() }
    await fulfillment(of: [held], timeout: 5)

    // Then
    verify(router, never()).push(with: any())
    await viewModel.setPhase(with: .active)
    await viewModel.setPhase(with: .active)

    await fulfillment(of: [continued], timeout: 5)
    await fulfillment(of: [continuedAgain], timeout: 0.5)
  }
}

private extension TestBiometryViewModel {

  func expectUnlockBeforeNavigation() -> XCTestExpectation {
    let opened = expectation(description: "wallet opened after the unlock")
    let unlocked = RecordingFlag()
    stub(interactor) { mock in
      when(mock.unlockSession()).then { unlocked.set() }
    }
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in
        if unlocked.isSet { opened.fulfill() }
      }
    }
    return opened
  }

  func stubDeviceLockState(_ state: DeviceLockState) {
    stub(interactor) { mock in
      when(mock.getDeviceLockState()).thenReturn(state)
    }
  }

  @MainActor
  func makeViewModel(
    isPreAuthorization: Bool,
    shouldInitializeBiometricOnCreate: Bool = false,
    navigationBackType: UIConfig.ThreeWayNavigationType? = nil
  ) -> BiometryViewModel<MockRouterHost> {
    BiometryViewModel(
      router: router,
      interactor: interactor,
      config: UIConfig.Biometry(
        navigationTitle: .enterYourPin,
        caption: .loginCaption,
        quickPinOnlyCaption: .loginCaptionQuickPinOnly,
        navigationSuccessType: .push(.featureDashboardModule(.dashboard)),
        navigationBackType: navigationBackType,
        isPreAuthorization: isPreAuthorization,
        shouldInitializeBiometricOnCreate: shouldInitializeBiometricOnCreate
      ),
      throttlePinInput: false
    )
  }
}
