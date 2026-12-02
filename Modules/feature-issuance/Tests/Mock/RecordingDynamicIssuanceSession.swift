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

@testable import feature_issuance
@testable import feature_test
@testable import logic_core
@testable import logic_test

final class RecordingDynamicIssuanceSession: Sendable {

  private enum Call: Sendable {
    case clear, stop
  }

  let coordinator = MockRemoteSessionCoordinator(session: Constants.mockPresentationSession)
  let stopped = XCTestExpectation(description: "Dynamic presentation stopped")
  private let calls = OSAllocatedUnfairLock(initialState: [Call]())
  private let walletController: MockWalletKitController

  var session: DynamicIssuanceSession {
    DynamicIssuanceSession(coordinator: coordinator, walletController: walletController)
  }

  init(walletController: MockWalletKitController = MockWalletKitController()) {
    self.walletController = walletController

    let calls = calls
    let stopped = stopped
    let coordinator = coordinator
    stub(walletController) { mock in
      when(mock.stopRemotePresentation(any())).then { candidate in
        if candidate === coordinator {
          calls.withLock { $0.append(.clear) }
        }
      }
    }
    stub(coordinator) { mock in
      when(mock.stopPresentation()).then { _ in
        calls.withLock { $0.append(.stop) }
        stopped.fulfill()
      }
    }
  }

  func assertClearedAndStopped(file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(calls.withLock { $0 }, [.clear, .stop], file: file, line: line)
  }
}
