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
/// A call that ends when the test says so.
public struct HeldCall: Sendable {
  private let reached = AsyncGate()
  private let ended = AsyncGate()

  public init() {}

  public func hold() async {
    await reached.open()
    await ended.wait()
  }

  /// Goes on after `seconds` also without the call, so that a test in which it never comes fails instead of hanging.
  public func waitUntilReached(seconds: Double = 5) async {
    let limit = Task {
      try? await Task.sleep(for: .seconds(seconds))
      await reached.open()
    }
    await reached.wait()
    limit.cancel()
  }

  public func end() async {
    await ended.open()
  }
}
