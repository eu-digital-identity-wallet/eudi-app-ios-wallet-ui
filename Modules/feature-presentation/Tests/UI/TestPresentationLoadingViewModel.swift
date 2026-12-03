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
import Observation
import logic_business
@testable import logic_core
@testable import logic_ui
@testable import feature_common
@testable import feature_presentation
@testable import logic_test
@testable import feature_test

final class TestPresentationLoadingViewModel: EudiTest {

  @MainActor
  func testRetry_WhenTheSendFailsAgain_ThenShowsTheRetryError() async {
    // Given
    let firstError = RuntimeError.customError("First send failed")
    let retryError = RuntimeError.customError("Retry failed")
    let interactor = MockPresentationInteractor()
    stub(interactor) { mock in
      when(mock.getSessionStatePublisher()).thenReturn(.success(AsyncStream { $0.finish() }))
      when(mock.getCoordinator()).thenReturn(.failure(firstError))
      when(mock.onSendResponse()).thenReturn(.failure(firstError), .failure(retryError))
    }
    let viewModel = makeViewModel(interactor: interactor, router: MockRouterHost())
    let errorShown = expectation(description: "Retry error shown")
    await viewModel.doWork()

    // When
    viewModel.viewState.error?.action?()
    withObservationTracking {
      _ = viewModel.viewState.error
    } onChange: {
      errorShown.fulfill()
    }

    // Then
    await fulfillment(of: [errorShown], timeout: 1)
    XCTAssertEqual(viewModel.viewState.error?.description, .custom(retryError.errorMessage))
    XCTAssertNotNil(viewModel.viewState.error?.action)
    verify(interactor, times(2)).onSendResponse()
  }

  @MainActor
  func testOnNavigate_WhenBackFollowsAFailedSend_ThenReturnsToRequestWithoutAnswering() async {
    // Given
    let coordinator = MockRemoteSessionCoordinator(session: Constants.mockPresentationSession)
    let interactor = MockPresentationInteractor()
    stub(interactor) { mock in
      when(mock.getSessionStatePublisher()).thenReturn(.success(AsyncStream { $0.finish() }))
      when(mock.getCoordinator()).thenReturn(.success(coordinator))
      when(mock.onSendResponse()).thenReturn(.failure(RuntimeError.genericError))
    }
    let router = MockRouterHost()
    stub(router) { mock in
      when(mock.popTo(with: any())).thenDoNothing()
    }
    let viewModel = makeViewModel(interactor: interactor, router: router)

    // When
    await viewModel.doWork()
    viewModel.viewState.error?.cancelAction()

    // Then
    let route = AppRoute.featurePresentationModule(
      .presentationRequest(presentationCoordinator: coordinator, originator: .featureDashboardModule(.dashboard))
    )
    verify(router).popTo(with: equal(to: route))
    verify(interactor).onSendResponse()
    verify(interactor, never()).onDeclineRequest()
  }

  @MainActor
  func testRetry_WhenTheSendSucceeds_ThenShowsSuccessWithTheVerifierRedirect() async {
    // Given
    let redirect = URL(string: "https://example.com/result")!
    let responses = AsyncStream<PresentationState>.makeStream()
    let successShown = expectation(description: "Success shown")
    let router = MockRouterHost()
    stub(router) { mock in
      when(mock.push(with: any())).then { _ in successShown.fulfill() }
    }
    let interactor = MockPresentationInteractor()
    stub(interactor) { mock in
      when(mock.getSessionStatePublisher()).thenReturn(.success(responses.stream))
      when(mock.getCoordinator()).thenReturn(.failure(RuntimeError.genericError))
      when(mock.onSendResponse()).thenReturn(.failure(RuntimeError.genericError)).then { _ in
        responses.continuation.yield(.responseSent(redirect))
        responses.continuation.finish()
        return .sent
      }
      when(mock.stopPresentation()).thenDoNothing()
    }
    let viewModel = makeViewModel(interactor: interactor, router: router)
    await viewModel.doWork()

    // When
    viewModel.viewState.error?.action?()

    // Then
    await fulfillment(of: [successShown], timeout: 1)
    let route = ArgumentCaptor<AppRoute>()
    verify(router).push(with: route.capture())
    guard case .featurePresentationModule(.presentationSuccess(let config, _))? = route.value,
          let success = config as? DocumentSuccessUIConfig else {
      return XCTFail("Expected presentation success")
    }
    XCTAssertEqual(success.successNavigation, .deepLink(link: redirect, popToScreen: .featureDashboardModule(.dashboard)))
  }

  @MainActor
  func testDoWork_WhenTheCoordinatorReportsErrors_ThenShowsOnlyTheSettledSendError() async {
    // Given
    let sendStarted = expectation(description: "Response send started")
    let gate = AsyncGate()
    let error = RuntimeError.customError("Send failed")
    let streamError = RuntimeError.customError("Earlier coordinator error")
    let coordinator = StubRemoteSessionCoordinator(state: .responseToSend(RequestItemsWrapper())) { _ in
      sendStarted.fulfill()
      await gate.wait()
      throw error
    }
    defer { coordinator.stopPresentation() }
    let interactor = PresentationInteractorImpl(
      with: coordinator,
      and: MockWalletKitController(),
      configUiLogic: MockConfigUiLogic(themeConfiguration: .default)
    )
    let viewModel = makeViewModel(interactor: interactor, router: MockRouterHost())
    let sending = Task { await viewModel.doWork() }
    await fulfillment(of: [sendStarted], timeout: 1)
    let errorShown = expectation(description: "Error shown")
    withObservationTracking {
      _ = viewModel.viewState.error
    } onChange: {
      errorShown.fulfill()
    }

    // When
    coordinator.setState(presentationState: .error(streamError))
    let earlyResult = await XCTWaiter.fulfillment(of: [errorShown], timeout: 0.2)
    await viewModel.doWork()
    let errorWhileSending = viewModel.viewState.error
    await gate.open()
    await sending.value
    let lateErrorShown = expectation(description: "Coordinator error replaced send error")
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
    XCTAssertNotNil(viewModel.viewState.error?.action)
  }
}

private extension TestPresentationLoadingViewModel {

  /// Builds the loading screen for a request from the dashboard.
  @MainActor
  func makeViewModel(
    interactor: PresentationInteractor,
    router: MockRouterHost
  ) -> PresentationLoadingViewModel<MockRouterHost, DocumentElementClaim> {
    .init(
      router: router,
      interactor: interactor,
      relyingParty: "Verifier",
      relyingPartyIsTrusted: true,
      originator: .featureDashboardModule(.dashboard),
      requestItems: []
    )
  }
}
