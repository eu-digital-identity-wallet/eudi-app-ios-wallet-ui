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
 * the Licence is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF
 * ANY KIND, either express or implied. See the Licence for the specific language
 * governing permissions and limitations under the Licence.
 */
import XCTest
import logic_business
@testable import logic_core
@testable import logic_test

final class TestProximitySessionCoordinatorError: EudiTest {

  func testStatusError_WhenTheReaderAuthenticationIsRefused_ThenTheStateSaysThePresentationIsBlocked() {
    // Given
    let session = PresentationSession.stoppableFixture(onStop: nil)
    let coordinator = ProximitySessionCoordinatorImpl(session: session)

    // When
    session.uiError = WalletError(description: "Reader auth signature validation failed", code: .notSecuredRequest)
    session.status = .error

    // Then
    guard case .error(let error) = coordinator.sendableCurrentValueSubject.getValue() else {
      return XCTFail("Expected an error state")
    }
    XCTAssertEqual(error.localizedDescription, WalletCoreError.presentationBlocked.localizedDescription)
  }

  func testReceiveRequest_WhenWalletKitRefusesTheRequestAsNotSecured_ThenTheStateSaysThePresentationIsBlocked() async {
    // Given
    let session = PresentationSession.refusingFixture(
      requestError: WalletError(description: "Reader authentication failed", code: .notSecuredRequest)
    )
    let coordinator = ProximitySessionCoordinatorImpl(session: session)

    // When
    _ = await session.receiveRequest()

    // Then
    guard case .error(let error) = coordinator.sendableCurrentValueSubject.getValue() else {
      return XCTFail("Expected an error state")
    }
    XCTAssertEqual(error.localizedDescription, WalletCoreError.presentationBlocked.localizedDescription)
  }

  func testStatusError_WhenAnotherErrorIsReported_ThenTheStateCarriesWalletKitsText() {
    // Given
    let session = PresentationSession.stoppableFixture(onStop: nil)
    let coordinator = ProximitySessionCoordinatorImpl(session: session)

    // When
    session.uiError = WalletError(description: "Other", code: .internalError)
    session.status = .error

    // Then
    guard case .error(let error) = coordinator.sendableCurrentValueSubject.getValue() else {
      return XCTFail("Expected an error state")
    }
    XCTAssertEqual(error.localizedDescription, RuntimeError.customError("Other").localizedDescription)
  }

  func testUiError_WhenSetWithoutAnErrorStatus_ThenTheStateIsLeftAlone() {
    // Given
    let session = PresentationSession.stoppableFixture(onStop: nil)
    let coordinator = ProximitySessionCoordinatorImpl(session: session)

    // When
    session.uiError = WalletError(description: "Reader auth signature validation failed", code: .notSecuredRequest)

    let state = coordinator.sendableCurrentValueSubject.getValue()

    // Then
    XCTAssertEqual(state, .loading)
  }

  func testSendResponse_WhenTheSendThrowsBeforeSuccess_ThenClassifiesTheFailure() async {
    // Given
    let expectedError = RuntimeError.customError("Send failed")
    let coordinator = ProximitySessionCoordinatorImpl(session: .answeringFixture { _ in throw expectedError })

    // When
    do {
      try await coordinator.sendResponse(response: RequestItemsWrapper())
      XCTFail("Expected a send failure")
    } catch {
      // Then
      guard case PresentationSessionError.proximitySendFailed(let underlyingError) = error else {
        return XCTFail("Expected the Bluetooth send failure")
      }
      XCTAssertEqual(underlyingError.localizedDescription, expectedError.localizedDescription)
    }
  }

  func testSendResponse_WhenWalletKitReportsSuccessAndThenThrows_ThenKeepsTheLocalError() async {
    // Given
    let expectedError = RuntimeError.customError("Local storage failed")
    let coordinator = ProximitySessionCoordinatorImpl(
      session: .answeringFixture(reportsResponseSent: true) { _ in throw expectedError }
    )

    // When
    do {
      try await coordinator.sendResponse(response: RequestItemsWrapper())
      XCTFail("Expected the original error")
    } catch {
      // Then
      XCTAssertTrue(error is RuntimeError)
      XCTAssertEqual(error.localizedDescription, expectedError.localizedDescription)
    }
  }

  func testSendResponse_WhenTheAttemptIsCancelled_ThenKeepsTheCancellationError() async {
    // Given
    let coordinator = ProximitySessionCoordinatorImpl(session: .answeringFixture { _ in throw CancellationError() })

    // When
    do {
      try await coordinator.sendResponse(response: RequestItemsWrapper())
      XCTFail("Expected cancellation")
    } catch {
      // Then
      XCTAssertTrue(error is CancellationError)
    }
  }
}
