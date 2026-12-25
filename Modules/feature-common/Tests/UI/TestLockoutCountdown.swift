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
import XCTest
@testable import logic_authentication
@testable import logic_resources
@testable import feature_common
@testable import logic_test

final class TestLockoutCountdown: EudiTest {

  @MainActor
  func testStartIfLockedOut_WhenNoLockoutIsRunning_ThenNothingHappens() async {
    // Given
    let screen = RecordingLockoutScreen(states: [.idle])

    // When
    await screen.countdown.startIfLockedOut()

    // Then
    XCTAssertEqual(screen.calls, [])
  }

  @MainActor
  func testStartIfLockedOut_WhenALockoutIsRunning_ThenItsTimeIsShownUntilItEnds() async {
    // Given
    let screen = RecordingLockoutScreen(
      states: [.active(remaining: 90, total: 90), .active(remaining: 88.2, total: 90), .idle]
    )

    // When
    await screen.countdown.startIfLockedOut()
    await screen.waitForCalls(3)

    // Then
    XCTAssertEqual(screen.calls, ["start 3 01:30", "tick 3 01:29", "end"])
  }

  /// A restart of the phone in the meantime begins the lockout again in full.
  @MainActor
  func testStart_WhenTheLockoutIsLongerThanExpected_ThenTheCountdownFollowsIt() async {
    // Given
    let screen = RecordingLockoutScreen(states: [.active(remaining: 30, total: 30), .idle])

    // When
    screen.countdown.start(remaining: 1)
    await screen.waitForCalls(3)

    // Then
    XCTAssertEqual(screen.calls, ["start 3 00:01", "tick 3 00:30", "end"])
  }

  @MainActor
  func testStart_WhenNoTimeIsLeft_ThenTheLockoutEndsAtOnce() async {
    // Given
    let screen = RecordingLockoutScreen(states: [])

    // When
    screen.countdown.start(remaining: 0)

    // Then
    XCTAssertEqual(screen.calls, ["end"])
  }

  @MainActor
  func testStart_WhenACountdownIsRunning_ThenOnlyTheNewOneGoesOn() async {
    // Given
    let screen = RecordingLockoutScreen(states: [.active(remaining: 29, total: 30), .idle])

    // When
    screen.countdown.start(remaining: 5)
    screen.countdown.start(remaining: 30)
    await screen.waitForCalls(4)
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(screen.calls, ["start 3 00:05", "start 3 00:30", "tick 3 00:29", "end"])
  }

  /// The right PIN, or a biometric success, ends the lockout at once.
  @MainActor
  func testStop_WhenACountdownIsRunning_ThenNoTickFollows() async {
    // Given
    let screen = RecordingLockoutScreen(states: [.active(remaining: 29, total: 30)])
    screen.countdown.start(remaining: 30)

    // When
    screen.countdown.stop()
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertEqual(screen.calls, ["start 3 00:30", "end"])
  }

  @MainActor
  func testDeinit_WhenACountdownIsRunning_ThenItDoesNotStayInMemory() async {
    // Given
    var countdown: LockoutCountdown? = LockoutCountdown(
      maxFailedPinAttempts: 3,
      tickInterval: 0.02,
      getPinLockoutState: { .active(remaining: 30, total: 30) },
      onStart: { _ in },
      onTick: { _ in },
      onEnd: {}
    )
    countdown?.start(remaining: 30)
    weak let releasedCountdown = countdown

    // When
    countdown = nil
    try? await Task.sleep(seconds: 0.2)

    // Then
    XCTAssertNil(releasedCountdown)
  }
}

/// Records what the countdown asks of its screen. Its states are read in their order, and the last one again.
@MainActor
private final class RecordingLockoutScreen {

  private(set) var calls: [String] = []

  private var states: [PinLockoutState]

  private(set) lazy var countdown = LockoutCountdown(
    maxFailedPinAttempts: 3,
    tickInterval: 0.02,
    getPinLockoutState: { [weak self] in await self?.nextState() ?? .idle },
    onStart: { [weak self] in self?.record("start", $0) },
    onTick: { [weak self] in self?.record("tick", $0) },
    onEnd: { [weak self] in self?.calls.append("end") }
  )

  init(states: [PinLockoutState]) {
    self.states = states
  }

  func waitForCalls(_ count: Int) async {
    for _ in 0..<100 where calls.count < count {
      try? await Task.sleep(seconds: 0.02)
    }
  }

  private func nextState() -> PinLockoutState {
    states.count > 1 ? states.removeFirst() : states.first ?? .idle
  }

  private func record(_ name: String, _ message: LocalizableStringKey) {
    guard case .quickPinLockedOut(let arguments) = message else { return }
    calls.append(([name] + arguments).joined(separator: " "))
  }
}
