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
import os
import logic_authentication
import logic_business
@testable import feature_common
@testable import logic_test
@testable import feature_test

final class TestQuickPinInteractor: EudiTest {

  var interactor: QuickPinInteractor!
  var pinStorageController: MockPinStorageController!
  var pinThrottleController: MockPinThrottleController!
  var authenticationConfig: MockAuthenticationConfig!
  var sessionController: MockSessionController!
  var deviceLockController: MockDeviceLockController!

  override func setUp() {
    self.pinStorageController = MockPinStorageController()
    self.pinThrottleController = MockPinThrottleController()
    self.authenticationConfig = MockAuthenticationConfig()
    self.sessionController = MockSessionController()
    self.deviceLockController = MockDeviceLockController()
    stub(deviceLockController) { mock in
      when(mock.isDeviceSecure()).thenReturn(true)
    }
    
    stub(authenticationConfig) { mock in
      when(mock.maxFailedPinAttempts.get).thenReturn(3)
      when(mock.pinLockoutDurations.get).thenReturn([30, 90, 300])
      when(mock.commonPins.get).thenReturn(["2580"])
      when(mock.requireDeviceSecure.get).thenReturn(false)
    }
    
    self.interactor = QuickPinInteractorImpl(
      pinStorageController: pinStorageController,
      pinThrottleController: pinThrottleController,
      authenticationConfig: authenticationConfig,
      sessionController: sessionController,
      deviceLockController: deviceLockController
    )
  }

  override func tearDown() {
    self.interactor = nil
    self.pinStorageController = nil
    self.pinThrottleController = nil
    self.authenticationConfig = nil
    self.sessionController = nil
  }

  func testUnlockSession_WhenCalled_ThenUnlocksTheSession() async {
    // Given
    stub(sessionController) { mock in
      when(mock.unlock()).thenDoNothing()
    }

    // When
    await interactor.unlockSession()

    // Then
    verify(sessionController).unlock()
  }
  
  func testSetPin_WhenNewPinIsSet_ThenVerifyAtLeastOnce() async {
    
    // Given
    let pin = "1357"
    stub(pinStorageController) { mock in
      when(mock.setPin(with: any())).thenDoNothing()
    }
    
    // When
    let state = await interactor.setPin(newPin: pin)
    
    // Then
    verify(pinStorageController).setPin(with: pin)
    guard case .success = state else {
      return XCTFail("Wrong state \(state)")
    }
  }

  func testSetPin_WhenStorageWriteFails_ThenReturnPartialStateFailure() async {
    // Given
    stub(pinStorageController) { mock in
      when(mock.setPin(with: any())).thenThrow(KeyChainError.writeFailed(status: errSecNotAvailable))
    }

    // When
    let state = await interactor.setPin(newPin: "1357")

    // Then
    guard case .failure(let error) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(error as? KeyChainError, .writeFailed(status: errSecNotAvailable))
  }

  func testChangePin_WhenStorageWriteFails_ThenReturnPartialStateFailure() async {
    // Given
    stub(pinStorageController) { mock in
      when(mock.isPinValid(with: any())).thenReturn(true)
      when(mock.setPin(with: any())).thenThrow(KeyChainError.writeFailed(status: errSecNotAvailable))
    }
    stubRecordedAttempt(.idle)

    // When
    let state = await interactor.changePin(currentPin: "1234", newPin: "2468")

    // Then
    guard case .failure(let error) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(error as? KeyChainError, .writeFailed(status: errSecNotAvailable))
  }

  func testHasPin_WhenStorageReadFails_ThenThrowsTheStorageError() async {
    // Given
    stub(pinStorageController) { mock in
      when(mock.hasPin()).thenThrow(KeyChainError.readFailed(status: errSecInteractionNotAllowed))
    }

    // Then
    do {
      _ = try await interactor.hasPin()
      XCTFail("Expected hasPin to throw")
    } catch {
      XCTAssertEqual(error as? KeyChainError, .readFailed(status: errSecInteractionNotAllowed))
    }
  }
  
  func testIsPinValid_WhenStoredAndProvidedPinsMatch_ThenReturnPartialStateSuccess() async {
    
    // Given
    let pin = "1234"
    stubRecordedAttempt(.idle)
    stub(pinStorageController) { mock in
      when(mock.isPinValid(with: any())).thenReturn(true)
    }
    
    // When
    let state = await interactor.isPinValid(pin: pin)
    
    // Then
    switch state {
    case .success:
      XCTAssert(true)
    default:
      XCTFail("Wrong state \(state)")
    }
  }
  
  func testIsPinValid_WhenStoredAndProvidedPinsDoNotMatch_ThenReturnPartialStateFailure() async {
    
    // Given
    let pin = "1234"
    stubRecordedAttempt(.idle)
    stub(pinStorageController) { mock in
      when(mock.isPinValid(with: any())).thenReturn(false)
    }
    
    // When
    let state = await interactor.isPinValid(pin: pin)
    
    // Then
    switch state {
    case .failure(let error):
      XCTAssertEqual(error.localizedDescription, AuthenticationError.quickPinInvalid.localizedDescription)
    default:
      XCTFail("Wrong state \(state)")
    }
  }
  
  func testHasPin_WhenThereIsAStoredPin_ThenReturnTrue() async throws {
    
    // Given
    stub(pinStorageController) { mock in
      when(mock.hasPin()).thenReturn(true)
    }
    
    // When
    let answer = try await interactor.hasPin()
    
    // Then
    XCTAssertTrue(answer)
  }
  
  func testHasPin_WhenThereIsNoStoredPin_ThenReturnFalse() async throws {
    
    // Given
    stub(pinStorageController) { mock in
      when(mock.hasPin()).thenReturn(false)
    }
    
    // When
    let answer = try await interactor.hasPin()
    
    // Then
    XCTAssertFalse(answer)
  }
  
  func testChangePin_WhenCurrentPinIsValid_ThenReturnPartialStateSuccess() async {
    
    // Given
    let newPin = "2468"
    let currentPin = "1234"
    stubRecordedAttempt(.idle)
    stub(pinStorageController) { mock in
      when(mock.isPinValid(with: any())).thenReturn(true)
    }
    stub(pinStorageController) { mock in
      when(mock.setPin(with: any())).thenDoNothing()
    }
    
    // When
    let state = await interactor.changePin(currentPin: currentPin, newPin: newPin)
    
    // Then
    verify(pinStorageController).setPin(with: newPin)
    
    switch state {
    case .success:
      XCTAssert(true)
    default:
      XCTFail("Wrong state \(state)")
    }
  }
  
  func testChangePin_WhenCurrentPinIsNotValid_ThenReturnPartialStateFailure() async {

    // Given
    let newPin = "2468"
    stubRecordedAttempt(.idle)
    stub(pinStorageController) { mock in
      when(mock.isPinValid(with: any())).thenReturn(false)
    }
    stub(pinStorageController) { mock in
      when(mock.setPin(with: any())).thenDoNothing()
    }

    // When
    let state = await interactor.changePin(currentPin: newPin, newPin: newPin)

    // Then
    verify(pinStorageController, times(0)).setPin(with: any())

    switch state {
    case .failure(let error):
      XCTAssertEqual(error.localizedDescription, AuthenticationError.quickPinInvalid.localizedDescription)
    default:
      XCTFail("Wrong state \(state)")
    }
  }

  func testGetPinLockoutState_WhenThrottleControllerReturnsIdle_ThenReturnsIdle() async {
    // Given
    stub(pinThrottleController) { mock in
      when(mock.getState()).thenReturn(.idle)
    }

    // When
    let state = await interactor.getPinLockoutState()

    // Then
    XCTAssertEqual(state, .idle)
    verify(pinThrottleController).getState()
  }

  func testGetPinLockoutState_WhenThrottleControllerReturnsActiveLockout_ThenForwardsLockout() async {
    // Given
    let expected: PinLockoutState = .active(remaining: 30, total: 90)
    stub(pinThrottleController) { mock in
      when(mock.getState()).thenReturn(expected)
    }

    // When
    let state = await interactor.getPinLockoutState()

    // Then
    XCTAssertEqual(state, expected)
    verify(pinThrottleController).getState()
  }

  func testIsPinValid_WhenTheAttemptCannotBeStored_ThenFailsAndDoesNotCheckThePin() async {
    // Given
    stub(pinStorageController) { mock in
      when(mock.isPinValid(with: any())).thenReturn(true)
    }
    stub(pinThrottleController) { mock in
      when(mock.recordAttempt()).thenThrow(KeyChainError.writeFailed(status: errSecDiskFull))
    }

    // When
    let state = await interactor.isPinValid(pin: "135792")

    // Then
    guard case .failure(let error) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(error as? KeyChainError, .writeFailed(status: errSecDiskFull))
    verify(pinStorageController, never()).isPinValid(with: any())
    verify(pinThrottleController, never()).recordSuccess()
  }

  func testIsPinValid_WhenTheLastAttemptAllowedIsRight_ThenCountsItBeforeTheCheckAndClearsItAfter() async {
    // Given
    let calls = OSAllocatedUnfairLock(initialState: [String]())
    stub(pinStorageController) { mock in
      when(mock.isPinValid(with: any())).then { _ in
        calls.withLock { $0.append("check") }
        return true
      }
    }
    stub(pinThrottleController) { mock in
      when(mock.recordAttempt()).then {
        calls.withLock { $0.append("count") }
        return .active(remaining: 30, total: 30)
      }
      when(mock.recordSuccess()).then { calls.withLock { $0.append("clear") } }
    }

    // When
    let state = await interactor.isPinValid(pin: "135792")

    // Then
    guard case .success = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(calls.withLock { $0 }, ["count", "check", "clear"])
  }

  func testIsPinValid_WhenTheLastAttemptAllowedIsWrong_ThenReturnsTheLockoutAndKeepsTheCount() async {
    // Given
    stub(pinStorageController) { mock in
      when(mock.isPinValid(with: any())).thenReturn(false)
    }
    stubRecordedAttempt(.active(remaining: 60, total: 300))

    // When
    let state = await interactor.isPinValid(pin: "135792")

    // Then
    guard case .lockedOut(let remaining) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(remaining, 60)
    verify(pinThrottleController, never()).recordSuccess()
  }

  func testChangePin_WhenTheAttemptCannotBeStored_ThenFailsAndStoresNothing() async {
    // Given
    stub(pinStorageController) { mock in
      when(mock.isPinValid(with: any())).thenReturn(true)
      when(mock.setPin(with: any())).thenDoNothing()
    }
    stub(pinThrottleController) { mock in
      when(mock.recordAttempt()).thenThrow(KeyChainError.writeFailed(status: errSecDiskFull))
    }

    // When
    let state = await interactor.changePin(currentPin: "135792", newPin: "246813")

    // Then
    guard case .failure(let error) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(error as? KeyChainError, .writeFailed(status: errSecDiskFull))
    verify(pinStorageController, never()).setPin(with: any())
  }

  func testChangePin_WhenTheLastAttemptAllowedIsWrong_ThenFailsAndStoresNothing() async {
    // Given
    stub(pinStorageController) { mock in
      when(mock.isPinValid(with: any())).thenReturn(false)
      when(mock.setPin(with: any())).thenDoNothing()
    }
    stubRecordedAttempt(.active(remaining: 30, total: 30))

    // When
    let state = await interactor.changePin(currentPin: "135792", newPin: "246813")

    // Then
    guard case .failure(let error) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(error as? AuthenticationError, .quickPinInvalid)
    verify(pinStorageController, never()).setPin(with: any())
  }

  func testSetPin_WhenThePinIsEasyToGuess_ThenRefusesItWithoutStoringIt() async {
    // Then
    for pin in ["1111", "1234", "9876", "2580"] {
      let state = await interactor.setPin(newPin: pin)

      guard case .failure(let error) = state else {
        return XCTFail("\(pin) was accepted")
      }
      XCTAssertEqual(error.localizedDescription, AuthenticationError.quickPinWeak.localizedDescription)
    }
    verify(pinStorageController, never()).setPin(with: any())
  }

  func testCheckNewPin_WhenThePinIsEasyToGuess_ThenFailsAndOtherwiseSucceeds() async {
    // When
    let result = await interactor.checkNewPin("0000")

    // Then
    guard case .failure = result else {
      return XCTFail("0000 was accepted")
    }
    guard case .success = await interactor.checkNewPin("1357") else {
      return XCTFail("1357 was refused")
    }
  }

  func testGetDeviceLockState_WhenAPasscodeIsSet_ThenIsSecure() async {
    // Given
    stubDeviceLock(isSecure: true, isRequired: true)

    // When
    let state = await interactor.getDeviceLockState()

    // Then
    XCTAssertEqual(state, .secure)
  }

  func testGetDeviceLockState_WhenNoPasscodeIsSet_ThenIsMissing() async {
    // Given
    stubDeviceLock(isSecure: false, isRequired: false)

    // When
    let state = await interactor.getDeviceLockState()

    // Then
    XCTAssertEqual(state, .missing)
  }

  func testGetDeviceLockState_WhenNoPasscodeIsSetAndOneIsRequired_ThenIsRequired() async {
    // Given
    stubDeviceLock(isSecure: false, isRequired: true)

    // When
    let state = await interactor.getDeviceLockState()

    // Then
    XCTAssertEqual(state, .required)
  }

  func testSetPin_WhenAPasscodeIsRequiredAndMissing_ThenRefusesIt() async {
    // Given
    stubDeviceLock(isSecure: false, isRequired: true)

    // When
    let state = await interactor.setPin(newPin: "1357")

    // Then
    guard case .failure(let error) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(error.localizedDescription, AuthenticationError.deviceLockRequired.localizedDescription)
    verify(pinStorageController, never()).setPin(with: any())
  }

  func testChangePin_WhenAPasscodeIsRequiredAndMissing_ThenStillChangesIt() async {
    // Given
    stubDeviceLock(isSecure: false, isRequired: true)
    stub(pinStorageController) { mock in
      when(mock.isPinValid(with: any())).thenReturn(true)
      when(mock.setPin(with: any())).thenDoNothing()
    }
    stubRecordedAttempt(.idle)

    // When
    let state = await interactor.changePin(currentPin: "1357", newPin: "2468")

    // Then
    guard case .success = state else {
      return XCTFail("Wrong state \(state)")
    }
  }

  func testUpdatePin_WhenAPasscodeIsRequiredAndMissing_ThenStillStoresTheNewPin() async {
    // Given
    stubDeviceLock(isSecure: false, isRequired: true)
    stub(pinStorageController) { mock in
      when(mock.setPin(with: any())).thenDoNothing()
    }

    // When
    let state = await interactor.updatePin(newPin: "2468")

    // Then
    guard case .success = state else {
      return XCTFail("Wrong state \(state)")
    }
    verify(pinStorageController).setPin(with: "2468")
  }

  func testUpdatePin_WhenTheNewPinIsEasyToGuess_ThenRefusesIt() async {
    // Given
    stub(pinStorageController) { mock in
      when(mock.setPin(with: any())).thenDoNothing()
    }

    // When
    let state = await interactor.updatePin(newPin: "111111")

    // Then
    guard case .failure(let error) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(error.localizedDescription, AuthenticationError.quickPinWeak.localizedDescription)
    verify(pinStorageController, never()).setPin(with: any())
  }

  private func stubRecordedAttempt(_ state: PinLockoutState) {
    stub(pinThrottleController) { mock in
      when(mock.recordAttempt()).thenReturn(state)
      when(mock.recordSuccess()).thenDoNothing()
    }
  }

  private func stubDeviceLock(isSecure: Bool, isRequired: Bool) {
    stub(deviceLockController) { mock in
      when(mock.isDeviceSecure()).thenReturn(isSecure)
    }
    stub(authenticationConfig) { mock in
      when(mock.requireDeviceSecure.get).thenReturn(isRequired)
    }
  }

}
