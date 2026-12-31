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
import logic_authentication
import logic_business
import logic_resources

/// Counts a PIN lockout down on a screen that asks for the PIN. It reads the state again at every tick: that clears a
/// lockout that has run its course, so a later restart doesn't begin it again.
@MainActor
final class LockoutCountdown {

  private let maxFailedPinAttempts: Int
  private let tickInterval: TimeInterval
  private let getPinLockoutState: @Sendable () async -> PinLockoutState
  private let onStart: @MainActor (LocalizableStringKey) -> Void
  private let onTick: @MainActor (LocalizableStringKey) -> Void
  private let onEnd: @MainActor () -> Void
  private var task: Task<Void, Never>?

  /// - Parameters:
  ///   - onStart: Receives the first text of a countdown.
  ///   - onTick: Receives the text of every tick after the first.
  ///   - onEnd: Called when no lockout is running any more.
  init(
    maxFailedPinAttempts: Int,
    tickInterval: TimeInterval = 1,
    getPinLockoutState: @escaping @Sendable () async -> PinLockoutState,
    onStart: @escaping @MainActor (LocalizableStringKey) -> Void,
    onTick: @escaping @MainActor (LocalizableStringKey) -> Void,
    onEnd: @escaping @MainActor () -> Void
  ) {
    self.maxFailedPinAttempts = maxFailedPinAttempts
    self.tickInterval = tickInterval
    self.getPinLockoutState = getPinLockoutState
    self.onStart = onStart
    self.onTick = onTick
    self.onEnd = onEnd
  }

  deinit {
    task?.cancel()
  }

  /// Starts the countdown of a lockout that is already running, if there is one.
  func startIfLockedOut() async {
    if case .active(let remaining, _) = await getPinLockoutState() {
      start(remaining: remaining)
    }
  }

  /// Starts a countdown in place of one that is running.
  func start(remaining: TimeInterval) {
    task?.cancel()

    guard remaining > 0 else {
      stop()
      return
    }

    onStart(message(remaining: remaining))

    task = Task { [weak self, tickInterval, getPinLockoutState] in
      while !Task.isCancelled {
        try? await Task.sleep(seconds: tickInterval)
        let state = await getPinLockoutState()
        guard !Task.isCancelled, let self else { return }
        switch state {
        case .active(let remaining, _):
          onTick(message(remaining: remaining))
        case .idle:
          stop()
          return
        }
      }
    }
  }

  /// Ends the countdown, for example after the right PIN.
  func stop() {
    task?.cancel()
    task = nil
    onEnd()
  }

  private func message(remaining: TimeInterval) -> LocalizableStringKey {
    let seconds = max(0, Int(ceil(remaining)))
    let mmss = String(format: "%02d:%02d", seconds / 60, seconds % 60)
    return .quickPinLockedOut(["\(maxFailedPinAttempts)", mmss])
  }
}
