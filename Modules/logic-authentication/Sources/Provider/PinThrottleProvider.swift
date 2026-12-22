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

public enum PinLockoutState: Sendable, Equatable {
  case idle
  case active(remaining: TimeInterval, total: TimeInterval)
}

protocol PinThrottleProvider: Sendable {

  /// Returns the current lockout state, evaluating the monotonic clock against persisted values.
  func getState() -> PinLockoutState

  /// Counts a PIN attempt as if its PIN were wrong. It is called before the PIN is checked, so that no PIN is ever
  /// checked without being counted. If the count reaches the configured threshold, a new lockout is started using the
  /// next duration from the configured list. `recordSuccess()` clears both when the PIN turns out to be right.
  ///
  /// - Returns: The `PinLockoutState` that applies if the PIN is wrong.
  /// - Throws: When the attempt could not be stored, in which case the PIN must not be checked.
  func recordAttempt() throws -> PinLockoutState

  /// Clears all throttle state (counters, lockout level, timestamps).
  /// Called after a successful authentication (PIN or biometric), which still stands when the state cannot be cleared.
  func recordSuccess()
}
