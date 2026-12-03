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
import UIKit
import Observation
import logic_business
@testable import logic_core
@testable import logic_ui
@testable import feature_common
@testable import feature_proximity
@testable import logic_test
@testable import feature_test

final class TestProximityLoadingViewModel: EudiTest {

  @MainActor
  func testDoWork_WhenTheResponseIsSent_ThenShowsSuccessAndStopsOnlyOnceTheReaderLeaves() async {
    // Given
    let router = MockRouterHost()
    let successShown = expectation(description: "success shown")
    let stopLeftToTheReader = expectation(description: "stop left to the reader")
    let stoppedAtOnce = expectation(description: "stopped at once")
    stoppedAtOnce.isInverted = true
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in successShown.fulfill() }
    }
    let interactor = MockProximityInteractor()
    stub(interactor) { mock in
      when(mock.getSessionStatePublisher()).thenReturn(.success(AsyncStream { $0.yield(.responseSent(nil)) }))
      when(mock.getCoordinator()).thenReturn(.failure(RuntimeError.genericError))
      when(mock.onSendResponse()).thenReturn(.sent)
      when(mock.stopPresentationOnceTheReaderLeaves()).then { stopLeftToTheReader.fulfill() }
      when(mock.stopPresentation()).then { stoppedAtOnce.fulfill() }
    }
    let viewModel = ProximityLoadingViewModel<MockRouterHost, DocumentElementClaim>(
      router: router,
      interactor: interactor,
      relyingParty: "Reader",
      relyingPartyIsTrusted: true,
      originator: .featureDashboardModule(.dashboard),
      requestItems: []
    )

    // When
    await viewModel.doWork()

    // Then
    await fulfillment(of: [stopLeftToTheReader, successShown, stoppedAtOnce], timeout: 1)
  }

  @MainActor
  func testDoWork_WhenTheBluetoothSendFails_ThenOnlyCloseStopsAndReturns() async throws {
    // Given
    let error = RuntimeError.customError("Bluetooth send failed")
    let interactor = MockProximityInteractor()
    let router = MockRouterHost()
    let sessionStopped = expectation(description: "Bluetooth session stopped")
    let originatorShown = expectation(description: "Proximity initiator shown")
    let originator = AppRoute.featureDashboardModule(.dashboard)
    let coordinator = MockProximitySessionCoordinator(session: Constants.mockPresentationSession)
    stub(router) { mock in
      when(mock.getCurrentScreen()).thenReturn(
        .featureProximityModule(
          .proximityLoader(
            relyingParty: "Reader",
            relyingPartyisTrusted: true,
            presentationCoordinator: coordinator,
            originator: originator,
            items: []
          )
        )
      )
      when(mock.popTo(with: any())).then { _ in originatorShown.fulfill() }
    }
    stub(interactor) { mock in
      when(mock.getSessionStatePublisher()).thenReturn(.success(AsyncStream { $0.finish() }))
      when(mock.getCoordinator()).thenReturn(.success(coordinator))
      when(mock.onSendResponse()).thenReturn(.sendFailed(error))
      when(mock.stopPresentation()).then { sessionStopped.fulfill() }
    }
    let viewModel = ProximityLoadingViewModel<MockRouterHost, DocumentElementClaim>(
      router: router,
      interactor: interactor,
      relyingParty: "Reader",
      relyingPartyIsTrusted: true,
      originator: originator,
      requestItems: []
    )

    // When
    await viewModel.doWork()
    let config = try XCTUnwrap(viewModel.viewState.error)
    config.cancelAction()
    config.cancelAction()

    // Then
    XCTAssertEqual(config.description, .custom(error.errorMessage))
    XCTAssertNil(config.action)
    await fulfillment(of: [sessionStopped, originatorShown], timeout: 1, enforceOrder: true)
    verify(router).popTo(with: equal(to: originator))
    verify(interactor).stopPresentation()
    verify(interactor).onSendResponse()
  }

  @MainActor
  func testClose_WhenANewerLoaderIsShowing_ThenStopsOnlyTheFailedSession() async throws {
    // Given
    let stopped = expectation(description: "Failed session stopped")
    let popped = expectation(description: "Newer loader was popped")
    popped.isInverted = true
    let error = RuntimeError.genericError
    let failed = MockProximitySessionCoordinator(session: Constants.mockPresentationSession)
    let newer = MockProximitySessionCoordinator(session: Constants.mockPresentationSession)
    let originator = AppRoute.featureDashboardModule(.dashboard)
    let interactor = MockProximityInteractor()
    let router = MockRouterHost()
    stub(interactor) { mock in
      when(mock.getSessionStatePublisher()).thenReturn(.success(AsyncStream { $0.finish() }))
      when(mock.getCoordinator()).thenReturn(.success(failed))
      when(mock.onSendResponse()).thenReturn(.sendFailed(error))
      when(mock.stopPresentation()).then { stopped.fulfill() }
    }
    stub(router) { mock in
      when(mock.getCurrentScreen()).thenReturn(
        .featureProximityModule(
          .proximityLoader(
            relyingParty: "New reader",
            relyingPartyisTrusted: true,
            presentationCoordinator: newer,
            originator: originator,
            items: []
          )
        )
      )
      when(mock.popTo(with: any())).then { _ in popped.fulfill() }
    }
    let viewModel = ProximityLoadingViewModel<MockRouterHost, DocumentElementClaim>(
      router: router,
      interactor: interactor,
      relyingParty: "Reader",
      relyingPartyIsTrusted: true,
      originator: originator,
      requestItems: []
    )
    await viewModel.doWork()
    let config = try XCTUnwrap(viewModel.viewState.error)

    // When
    config.cancelAction()

    // Then
    await fulfillment(of: [stopped, popped], timeout: 0.3)
    verify(router, never()).popTo(with: any())
  }

  @MainActor
  func testDoWork_WhenTheSendCannotStart_ThenKeepsTryAgain() async throws {
    // Given
    let interactor = MockProximityInteractor()
    let error = PresentationSessionError.invalidState
    stub(interactor) { mock in
      when(mock.getSessionStatePublisher()).thenReturn(.success(AsyncStream { $0.finish() }))
      when(mock.getCoordinator()).thenReturn(.failure(error))
      when(mock.onSendResponse()).thenReturn(.failure(error))
    }
    let viewModel = ProximityLoadingViewModel<MockRouterHost, DocumentElementClaim>(
      router: MockRouterHost(),
      interactor: interactor,
      relyingParty: "Reader",
      relyingPartyIsTrusted: true,
      originator: .featureDashboardModule(.dashboard),
      requestItems: []
    )

    // When
    await viewModel.doWork()

    // Then
    let config = try XCTUnwrap(viewModel.viewState.error)
    XCTAssertEqual(config.description, .custom(error.errorMessage))
    XCTAssertNotNil(config.action)
    verify(interactor, never()).stopPresentation()
  }

  @MainActor
  func testDoWork_WhenWalletKitPublishesASendError_ThenWaitsForTheSendResult() async {
    // Given
    let error = RuntimeError.customError("Bluetooth send failed")
    let streamError = RuntimeError.customError("Coordinator reported an error")
    let sendGate = AsyncGate()
    let sendStarted = expectation(description: "Bluetooth send started")
    let earlyErrorShown = expectation(description: "An error was shown before the send finished")
    let coordinator = StubProximitySessionCoordinator(state: .responseToSend(RequestItemsWrapper())) {
      sendStarted.fulfill()
      await sendGate.wait()
      throw PresentationSessionError.proximitySendFailed(error)
    }
    defer { coordinator.stopPresentation() }
    let interactor = ProximityInteractorImpl(
      with: coordinator,
      and: MockWalletKitController(),
      configUiLogic: MockConfigUiLogic(themeConfiguration: .default)
    )
    let viewModel = ProximityLoadingViewModel<MockRouterHost, DocumentElementClaim>(
      router: MockRouterHost(),
      interactor: interactor,
      relyingParty: "Reader",
      relyingPartyIsTrusted: true,
      originator: .featureDashboardModule(.dashboard),
      requestItems: []
    )
    let sending = Task { await viewModel.doWork() }
    await fulfillment(of: [sendStarted], timeout: 1)
    withObservationTracking {
      _ = viewModel.viewState.error
    } onChange: {
      earlyErrorShown.fulfill()
    }

    // When
    coordinator.setState(presentationState: .error(streamError))
    let earlyResult = await XCTWaiter.fulfillment(of: [earlyErrorShown], timeout: 0.2)
    await viewModel.doWork()
    let errorWhileSending = viewModel.viewState.error
    await sendGate.open()
    await sending.value
    let lateErrorShown = expectation(description: "A late error replaced the send failure")
    withObservationTracking {
      _ = viewModel.viewState.error
    } onChange: {
      lateErrorShown.fulfill()
    }
    coordinator.setState(presentationState: .error(streamError))
    let lateResult = await XCTWaiter.fulfillment(of: [lateErrorShown], timeout: 0.2)

    // Then
    XCTAssertEqual(earlyResult, .timedOut)
    XCTAssertNil(errorWhileSending)
    XCTAssertEqual(lateResult, .timedOut)
    XCTAssertEqual(viewModel.viewState.error?.description, .custom(error.errorMessage))
    XCTAssertNil(viewModel.viewState.error?.action)
  }
}

/// Lets a test suspend a Bluetooth send while it publishes a coordinator state change.
private final class StubProximitySessionCoordinator: ProximitySessionCoordinator {

  let sendableCurrentValueSubject: SendableCurrentValueSubject<PresentationState>
  let relyingPartyRegistration: WrpRegistrationPolicy? = nil
  let relyingPartyWarningViolations: [String] = []
  let isRelyingPartyNotBoundToRequester = false
  let transactionIdentifier = "transaction"

  private let onSend: @Sendable () async throws -> Void

  convenience init(session: PresentationSession) {
    self.init(state: .loading, onSend: {})
  }

  init(state: PresentationState, onSend: @escaping @Sendable () async throws -> Void) {
    sendableCurrentValueSubject = .init(state)
    self.onSend = onSend
  }

  func initialize() async {}

  func startQrEngagement() async throws -> UIImage {
    throw PresentationSessionError.invalidState
  }

  func requestReceived() async throws -> PresentationRequest {
    throw PresentationSessionError.invalidState
  }

  func sendResponse(response: RequestItemConvertible) async throws {
    try await onSend()
  }

  func getState() async -> PresentationState {
    sendableCurrentValueSubject.getValue()
  }

  func getStream() -> AsyncStream<PresentationState> {
    sendableCurrentValueSubject.getAsyncStream()
  }

  func setState(presentationState: PresentationState) {
    sendableCurrentValueSubject.setValue(presentationState)
  }

  func stopPresentation() {
    sendableCurrentValueSubject.complete()
  }

  func waitForReaderDisconnect() async -> Bool { false }
}
