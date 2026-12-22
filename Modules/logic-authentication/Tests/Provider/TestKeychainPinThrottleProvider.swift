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
import Cuckoo
@testable import logic_test
@testable import logic_authentication
@testable import logic_business

final class TestKeychainPinThrottleProvider: EudiTest {

  private var storedValues: [String: String] = [:]
  private var isReadFailing = false
  private var failingReadKeys: [KeychainPinThrottleProvider.KeyIdentifier] = []
  private var failingWriteKeys: [KeychainPinThrottleProvider.KeyIdentifier] = []
  private let clock = OSAllocatedUnfairLock(initialState: TimeInterval(1_000))
  private let bootSession = OSAllocatedUnfairLock(initialState: "boot-1")

  private var provider: PinThrottleProvider!
  private var keyChainController: MockKeyChainController!
  private var authenticationConfig: MockAuthenticationConfig!

  override func setUp() {
    super.setUp()
    self.storedValues = [:]
    self.isReadFailing = false
    self.failingReadKeys = []
    self.failingWriteKeys = []
    self.keyChainController = MockKeyChainController()
    self.authenticationConfig = MockAuthenticationConfig()

    stubAuthenticationConfig(maxAttempts: 3, durations: [30, 90, 300])
    stubKeyChainController()

    self.provider = makeProvider()
  }

  override func tearDown() {
    self.provider = nil
    self.keyChainController = nil
    self.authenticationConfig = nil
    self.storedValues.removeAll()
    super.tearDown()
  }

  func testGetState_WhenNothingPersisted_ThenIdle() {
    // When
    let result = provider.getState()

    // Then
    XCTAssertEqual(result, .idle)
  }

  func testGetState_WhenTheLockoutRuns_ThenCountsDownOnTheMonotonicClock() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }

    // When
    advance(by: 5)

    // Then
    XCTAssertEqual(provider.getState(), .active(remaining: 25, total: 30))

    // When
    advance(by: 26)

    // Then
    XCTAssertEqual(provider.getState(), .idle)
  }

  /// The clock stays past the lockout's start, so that only the change of boot can restart it.
  func testGetState_WhenTheDeviceRestartedDuringALockout_ThenTheLockoutBeginsAgainInFull() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }
    advance(by: 20)
    bootSession.withLock { $0 = "boot-2" }

    // When
    let result = provider.getState()

    // Then
    XCTAssertEqual(result, .active(remaining: 30, total: 30))

    // When
    advance(by: 10)

    // Then
    XCTAssertEqual(provider.getState(), .active(remaining: 20, total: 30))
  }

  func testGetState_WhenTheDeviceRestartsAfterTheLockoutRanItsCourse_ThenNoLockoutBegins() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }
    advance(by: 30)

    // When
    let result = provider.getState()

    // Then
    XCTAssertEqual(result, .idle)

    // When
    bootSession.withLock { $0 = "boot-2" }
    clock.withLock { $0 = 5 }

    // Then
    XCTAssertEqual(provider.getState(), .idle)
    XCTAssertEqual(storedValues[KeychainPinThrottleProvider.KeyIdentifier.pinLockoutLevel.rawValue], "1")
  }

  /// An attempt recorded while a lockout runs, such as one from the extension's PIN screen that read the state before
  /// the lockout began, keeps the lockout running.
  func testRecordAttempt_WhenALockoutRuns_ThenItKeepsRunning() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }
    advance(by: 10)

    // When
    _ = try provider.recordAttempt()

    // Then
    XCTAssertEqual(provider.getState(), .active(remaining: 20, total: 30))
  }

  /// No screen read the state after the countdown; the next wrong PIN clears it.
  func testRecordAttempt_WhenALockoutEndedUnseen_ThenARestartBeginsNoLockout() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }
    advance(by: 30)

    // When
    let result = try provider.recordAttempt()

    // Then
    XCTAssertEqual(result, .idle)

    // When
    bootSession.withLock { $0 = "boot-2" }
    clock.withLock { $0 = 5 }

    // Then
    XCTAssertEqual(provider.getState(), .idle)
  }

  func testGetState_WhenTheClockIsBeforeTheLockoutStarted_ThenTheLockoutBeginsAgainInFull() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }
    clock.withLock { $0 = 10 }

    // When
    let result = provider.getState()

    // Then
    XCTAssertEqual(result, .active(remaining: 30, total: 30))
  }

  func testGetState_WhenTheKeychainCannotBeRead_ThenLocksForTheLongestDuration() {
    // Given
    isReadFailing = true

    // When
    let result = provider.getState()

    // Then
    XCTAssertEqual(result, .active(remaining: 300, total: 300))
  }

  func testRecordAttempt_WhenTheKeychainCannotBeRead_ThenThrowsAndWritesNothing() {
    // Given
    isReadFailing = true

    // When
    XCTAssertThrowsError(try provider.recordAttempt()) { error in
      // Then
      XCTAssertEqual(error as? KeyChainError, .readFailed(status: errSecInteractionNotAllowed))
    }
    XCTAssertTrue(storedValues.isEmpty)
  }

  func testRecordAttempt_WhenTheCounterOrTheLockoutLevelCannotBeRead_ThenThrowsAndWritesNothing() {
    let keys: [KeychainPinThrottleProvider.KeyIdentifier] = [.pinFailedAttempts, .pinLockoutLevel]
    for key in keys {
      // Given
      failingReadKeys = [key]

      // When
      XCTAssertThrowsError(try provider.recordAttempt(), key.rawValue) { error in
        // Then
        XCTAssertEqual(error as? KeyChainError, .readFailed(status: errSecInteractionNotAllowed), key.rawValue)
      }
      XCTAssertTrue(storedValues.isEmpty, key.rawValue)
    }
  }

  func testRecordAttempt_WhenTheCounterCannotBeWritten_ThenThrowsEveryTimeAndAfterARestartOfTheApp() {
    // Given
    failingWriteKeys = [.pinFailedAttempts]
    let restartedProvider = makeProvider()

    for provider in [provider, provider, provider, provider, restartedProvider] {
      // When
      XCTAssertThrowsError(try provider?.recordAttempt()) { error in
        // Then
        XCTAssertEqual(error as? KeyChainError, .writeFailed(status: errSecDiskFull))
      }
    }
    XCTAssertTrue(storedValues.isEmpty)
  }

  /// Each value of the last attempt allowed fails in turn. The attempt is refused and the counter keeps the attempts
  /// before it, so the next attempt that can be stored starts the lockout. It is the first one again, unless only the
  /// counter was left to write.
  func testRecordAttempt_WhenAValueOfTheLockoutCannotBeWritten_ThenThrowsAndTheAttemptsStayCounted() throws {
    let keys: [KeychainPinThrottleProvider.KeyIdentifier] = [
      .pinLockoutStartedAtUptime, .pinLockoutDuration, .pinLockoutBootSession, .pinLockoutLevel, .pinFailedAttempts
    ]
    for key in keys {
      // Given
      storedValues = [:]
      for _ in 0..<2 { _ = try provider.recordAttempt() }
      failingWriteKeys = [key]

      // When
      XCTAssertThrowsError(try provider.recordAttempt(), key.rawValue)

      // Then
      XCTAssertEqual(readInt(forKey: .pinFailedAttempts), 2, key.rawValue)

      // When
      failingWriteKeys = []
      let result = try provider.recordAttempt()

      // Then
      let duration: TimeInterval = key == .pinFailedAttempts ? 90 : 30
      XCTAssertEqual(result, .active(remaining: duration, total: duration), key.rawValue)
      XCTAssertEqual(provider.getState(), result, key.rawValue)
    }
  }

  func testRecordAttempt_WhenTheCounterCannotBeCleared_ThenTheLockoutAlreadyRuns() throws {
    // Given
    for _ in 0..<2 { _ = try provider.recordAttempt() }
    failingWriteKeys = [.pinFailedAttempts]

    // When
    XCTAssertThrowsError(try provider.recordAttempt())

    // Then
    XCTAssertEqual(provider.getState(), .active(remaining: 30, total: 30))
  }

  func testRecordAttempt_WhenAnEndedLockoutCannotBeCleared_ThenTheAttemptStillCounts() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }
    advance(by: 30)
    failingWriteKeys = [.pinLockoutStartedAtUptime]

    // When
    let result = try provider.recordAttempt()

    // Then
    XCTAssertEqual(result, .idle)
    XCTAssertEqual(readInt(forKey: .pinFailedAttempts), 1)
  }

  func testGetState_WhenTheLockoutCannotBeWrittenAfterARestart_ThenItStillBeginsAgainInFull() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }
    failingWriteKeys = [.pinLockoutStartedAtUptime]
    bootSession.withLock { $0 = "boot-2" }

    // When
    let result = provider.getState()

    // Then
    XCTAssertEqual(result, .active(remaining: 30, total: 30))
  }

  func testGetState_WhenAnEndedLockoutCannotBeCleared_ThenItIsStillOver() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }
    failingWriteKeys = [.pinLockoutStartedAtUptime]
    advance(by: 30)

    // When
    let result = provider.getState()

    // Then
    XCTAssertEqual(result, .idle)
  }

  func testRecordSuccess_WhenTheLockoutLevelCannotBeCleared_ThenTheLockoutStays() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }
    failingWriteKeys = [.pinLockoutLevel]

    // When
    provider.recordSuccess()

    // Then
    XCTAssertEqual(provider.getState(), .active(remaining: 30, total: 30))
    XCTAssertEqual(readInt(forKey: .pinLockoutLevel), 1)
  }

  func testRecordAttempt_WhenBelowThreshold_ThenIdleAndCounterIncremented() throws {
    // When
    let result = try provider.recordAttempt()

    // Then
    XCTAssertEqual(result, .idle)
    XCTAssertEqual(readInt(forKey: .pinFailedAttempts), 1)

    // When
    let result2 = try provider.recordAttempt()

    // Then
    XCTAssertEqual(result2, .idle)
    XCTAssertEqual(readInt(forKey: .pinFailedAttempts), 2)

    XCTAssertEqual(readInt(forKey: .pinLockoutLevel), 0)
    XCTAssertNil(storedValues[KeychainPinThrottleProvider.KeyIdentifier.pinLockoutStartedAtUptime.rawValue])
  }

  func testRecordAttempt_WhenThirdFailure_ThenStartsFirstLockoutWith30s() throws {
    // Given
    _ = try provider.recordAttempt()
    _ = try provider.recordAttempt()

    // When
    let result = try provider.recordAttempt()

    // Then
    XCTAssertEqual(result, .active(remaining: 30, total: 30))
    XCTAssertEqual(readInt(forKey: .pinFailedAttempts), 0)
    XCTAssertEqual(readInt(forKey: .pinLockoutLevel), 1)
    XCTAssertEqual(readDouble(forKey: .pinLockoutStartedAtUptime), 1_000)
    XCTAssertEqual(readDouble(forKey: .pinLockoutDuration), 30)
    XCTAssertEqual(storedValues[KeychainPinThrottleProvider.KeyIdentifier.pinLockoutBootSession.rawValue], "boot-1")
  }

  func testRecordAttempt_WhenSecondLockoutBatch_ThenEscalatesTo90s() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }
    for _ in 0..<2 { _ = try provider.recordAttempt() }

    // When
    let result = try provider.recordAttempt()

    // Then
    XCTAssertEqual(result, .active(remaining: 90, total: 90))
    XCTAssertEqual(readInt(forKey: .pinFailedAttempts), 0)
    XCTAssertEqual(readInt(forKey: .pinLockoutLevel), 2)
  }

  func testRecordAttempt_WhenThirdLockoutBatch_ThenEscalatesTo300s() throws {
    // Given
    var lastResult: PinLockoutState = .idle

    // When
    for _ in 0..<9 {
      lastResult = try provider.recordAttempt()
    }

    // Then
    XCTAssertEqual(lastResult, .active(remaining: 300, total: 300))
    XCTAssertEqual(readInt(forKey: .pinLockoutLevel), 3)
  }

  func testRecordAttempt_WhenLevelExceedsDurations_ThenReusesLastDuration() throws {
    // Given
    var lastResult: PinLockoutState = .idle

    // When
    for _ in 0..<12 {
      lastResult = try provider.recordAttempt()
    }

    // Then
    XCTAssertEqual(lastResult, .active(remaining: 300, total: 300))
    XCTAssertEqual(readInt(forKey: .pinLockoutLevel), 4)
  }

  func testRecordAttempt_WhenDurationsEmpty_ThenReturnsActiveWithZeroDuration() throws {
    // Given
    stubAuthenticationConfig(maxAttempts: 3, durations: [])

    _ = try provider.recordAttempt()
    _ = try provider.recordAttempt()

    // When
    let result = try provider.recordAttempt()

    // Then
    XCTAssertEqual(result, .active(remaining: 0, total: 0))
  }

  func testRecordSuccess_WhenCalled_ThenClearsAllPersistedStateAndTheWallClockValuesOfEarlierBuilds() throws {
    // Given
    storedValues[KeychainPinThrottleProvider.KeyIdentifier.pinLockoutStartedAt.rawValue] = "1700000000"
    storedValues[KeychainPinThrottleProvider.KeyIdentifier.pinLockoutEndsAt.rawValue] = "1700000030"
    for _ in 0..<5 { _ = try provider.recordAttempt() }
    XCTAssertGreaterThan(readInt(forKey: .pinLockoutLevel), 0)

    // When
    provider.recordSuccess()

    // Then
    XCTAssertEqual(readInt(forKey: .pinFailedAttempts), 0)
    XCTAssertEqual(readInt(forKey: .pinLockoutLevel), 0)
    XCTAssertEqual(readDouble(forKey: .pinLockoutStartedAtUptime), 0)
    XCTAssertEqual(readDouble(forKey: .pinLockoutDuration), 0)
    XCTAssertNil(storedValues[KeychainPinThrottleProvider.KeyIdentifier.pinLockoutBootSession.rawValue])
    XCTAssertNil(storedValues[KeychainPinThrottleProvider.KeyIdentifier.pinLockoutStartedAt.rawValue])
    XCTAssertNil(storedValues[KeychainPinThrottleProvider.KeyIdentifier.pinLockoutEndsAt.rawValue])
    XCTAssertEqual(provider.getState(), .idle)
  }

  func testRecordAttempt_WhenFailuresFollowASuccessReset_ThenNextLockoutStartsAt30sAgain() throws {
    // Given
    for _ in 0..<3 { _ = try provider.recordAttempt() }
    provider.recordSuccess()

    for _ in 0..<2 { _ = try provider.recordAttempt() }

    // When
    let result = try provider.recordAttempt()

    // Then
    XCTAssertEqual(result, .active(remaining: 30, total: 30))
    XCTAssertEqual(readInt(forKey: .pinLockoutLevel), 1)
  }

  func testGetState_WhenStoredValuesAreNonNumeric_ThenIdle() {
    // Given
    storedValues[KeychainPinThrottleProvider.KeyIdentifier.pinLockoutStartedAtUptime.rawValue] = "not-a-number"
    storedValues[KeychainPinThrottleProvider.KeyIdentifier.pinLockoutDuration.rawValue] = "also-bad"

    // When
    let result = provider.getState()

    // Then
    XCTAssertEqual(result, .idle)
  }

  func testRecordAttempt_WhenStoredCounterIsNonNumeric_ThenTreatsAsZero() throws {
    // Given
    storedValues[KeychainPinThrottleProvider.KeyIdentifier.pinFailedAttempts.rawValue] = "garbage"

    // When
    let result = try provider.recordAttempt()

    // Then
    XCTAssertEqual(result, .idle)
    XCTAssertEqual(readInt(forKey: .pinFailedAttempts), 1)
  }
}

private extension TestKeychainPinThrottleProvider {

  func makeProvider() -> PinThrottleProvider {
    let clock = self.clock
    let bootSession = self.bootSession
    return KeychainPinThrottleProvider(
      keyChainController: keyChainController,
      authenticationConfig: authenticationConfig,
      now: { clock.withLock { $0 } },
      bootSessionIdentifier: { bootSession.withLock { $0 } }
    )
  }

  func advance(by seconds: TimeInterval) {
    clock.withLock { $0 += seconds }
  }

  func stubAuthenticationConfig(maxAttempts: Int, durations: [TimeInterval]) {
    stub(authenticationConfig) { mock in
      when(mock.maxFailedPinAttempts.get).thenReturn(maxAttempts)
      when(mock.pinLockoutDurations.get).thenReturn(durations)
    }
  }

  func stubKeyChainController() {
    stub(keyChainController) { mock in
      when(mock.saveValue(key: any(), value: any(String.self))).then { [weak self] (key, value) in
        guard let self else { return }
        if self.failingWriteKeys.contains(where: { $0.value == key.value }) {
          throw KeyChainError.writeFailed(status: errSecDiskFull)
        }
        self.storedValues[key.value] = value
      }
      when(mock.fetchValue(key: any())).then { [weak self] key in
        guard let self else { return nil }
        if self.isReadFailing || self.failingReadKeys.contains(where: { $0.value == key.value }) {
          throw KeyChainError.readFailed(status: errSecInteractionNotAllowed)
        }
        return self.storedValues[key.value]
      }
      when(mock.removeObject(key: any())).then { [weak self] key in
        self?.storedValues.removeValue(forKey: key.value)
      }
    }
  }

  func readInt(forKey key: KeychainPinThrottleProvider.KeyIdentifier) -> Int {
    Int(storedValues[key.rawValue] ?? "0") ?? 0
  }

  func readDouble(forKey key: KeychainPinThrottleProvider.KeyIdentifier) -> Double {
    Double(storedValues[key.rawValue] ?? "0") ?? 0
  }
}
