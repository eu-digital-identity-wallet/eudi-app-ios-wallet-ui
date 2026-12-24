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
import os
import logic_business
import feature_common
import EudiWalletKit
@testable import logic_core
@testable import feature_presentation
@testable import logic_test
@testable import feature_test

final class TestPresentationInteractor: EudiTest {
  var interactor: PresentationInteractor!
  var walletKitController: MockWalletKitController!
  var configUiLogic: MockConfigUiLogic!
  var presentationCoordinator: MockRemoteSessionCoordinator!

  override func setUp() {
    walletKitController = MockWalletKitController()
    configUiLogic = MockConfigUiLogic(themeConfiguration: .default)
    stub(configUiLogic) { mock in
      when(mock.userImageClaimKeys.get).thenReturn(["portrait", "picture"])
    }
    presentationCoordinator = MockRemoteSessionCoordinator(
      session: Constants.mockPresentationSession
    )

    stub(presentationCoordinator) { mock in
      when(mock.stopPresentation()).thenDoNothing()
      // Requests without a registration certificate: no policy, no violations.
      when(mock.relyingPartyRegistration.get).thenReturn(nil)
      when(mock.relyingPartyWarningViolations.get).thenReturn([])
      when(mock.isRelyingPartyNotBoundToRequester.get).thenReturn(false)
      when(mock.transactionIdentifier.get).thenReturn("transaction")
    }

    stub(walletKitController) { mock in
      // Registration mapping is exercised by its own tests; here it just needs to resolve.
      when(
        mock.getVerifierRegistration(
          policy: any(),
          trustViolations: any(),
          overaskedClaims: any(),
          verifierName: any(),
          verifierIsTrusted: any(),
          isNotBoundToRequester: any(),
          transactionIdentifier: any()
        )
      ).thenReturn(
        RelyingPartyRegistration(
          name: nil,
          uniqueId: nil,
          isVerified: true,
          logoUrl: nil,
          registration: .notSupported
        )
      )
    }

    interactor = PresentationInteractorImpl(
      with: presentationCoordinator,
      and: walletKitController,
      configUiLogic: configUiLogic
    )
  }

  override func tearDown() {
    interactor = nil
    walletKitController = nil
    presentationCoordinator = nil
  }

  func testGetSessionStatePublisher_WhenActiveCoordinatorReturnsStream_ThenResultIsSuccessWithThatStream() async {
    // Given
    let expectedStream: AsyncStream<PresentationState> = AsyncStream { _ in }

    stub(presentationCoordinator) { mock in
      when(mock.getStream()).thenReturn(expectedStream)
    }

    // When
    let result = await interactor.getSessionStatePublisher()

    // Then
    switch result {
      case .success(let stream):
        XCTAssertNotNil(stream)
      default:
        XCTFail("Expected success but got \(result)")
    }
  }

  func testGetCoordinator_WhenActiveCoordinatorExists_ThenReturnsSuccessWithCoordinator() async {
    // Given
    let expectedStream: AsyncStream<PresentationState> = AsyncStream { _ in }

    stub(presentationCoordinator) { mock in
      when(mock.getStream()).thenReturn(expectedStream)
    }

    // When
    let result = await interactor.getCoordinator()

    // Then
    switch result {
      case .success(let stream):
        XCTAssertNotNil(stream)
      default:
        XCTFail("Expected success but got \(result)")
    }
  }

  func testGetCoordinator_WhenBuilt_ThenReturnsTheCoordinatorOfItsRoute() async {
    // When
    let result = await interactor.getCoordinator()

    // Then
    guard case .success(let coordinator) = result else {
      return XCTFail("Expected success but got \(result)")
    }
    XCTAssertTrue(coordinator as AnyObject === presentationCoordinator)
  }

  func testOnSendResponse_WhenAnotherSessionHasStarted_ThenSendsOnTheCoordinatorOfItsRoute() async {
    // Given
    let otherCoordinator = MockRemoteSessionCoordinator(session: Constants.mockPresentationSession)
    let otherInteractor = PresentationInteractorImpl(
      with: otherCoordinator,
      and: walletKitController,
      configUiLogic: configUiLogic
    )
    stub(presentationCoordinator) { mock in
      when(mock.getState()).thenReturn(.responseToSend(Self.mockRequestItems))
      when(mock.sendResponse(response: any())).thenDoNothing()
    }
    stub(otherCoordinator) { mock in
      when(mock.getState()).thenReturn(.loading)
    }

    // When
    _ = await otherInteractor.getCoordinator()
    let result = await interactor.onSendResponse()

    // Then
    guard case .sent = result else {
      return XCTFail("Expected sent but got \(result)")
    }
    verify(presentationCoordinator).sendResponse(response: any())
    verify(otherCoordinator, never()).sendResponse(response: any())
  }

  func testStoreDynamicIssuancePendingUrl_WhenCalledWithUrl_ThenCallsWalletKitControllerStoreDynamicIssuancePendingUrl() async {
    // Given
    let expectedURL = URL(string: "https://example.com/pending")!

    stub(walletKitController) { mock in
      when(mock.storeDynamicIssuancePendingUrl(with: any())).thenDoNothing()
    }

    // When
    await interactor.storeDynamicIssuancePendingUrl(with: expectedURL)

    // Then
    verify(walletKitController).storeDynamicIssuancePendingUrl(with: any())
  }

  func testStopPresentation_WhenInteractorMethodCalled_ThenStopsOnlyItsOwnSession() async {
    // Given
    let ownSession = presentationCoordinator!
    stub(walletKitController) { mock in
      when(mock.stopRemotePresentation(any())).thenDoNothing()
    }

    // When
    await interactor.stopPresentation()

    // Then
    verify(walletKitController).stopRemotePresentation(ParameterMatcher { $0 === ownSession })
    verify(walletKitController, never()).stopPresentation()
    verify(presentationCoordinator).stopPresentation()
  }

  func testOnDeclineRequest_WhenTheDeclineIsSent_ThenStopsOnlyItsOwnSession() async {
    // Given
    let ownSession = presentationCoordinator!
    stub(presentationCoordinator) { mock in
      when(mock.declineResponse()).thenDoNothing()
    }
    stub(walletKitController) { mock in
      when(mock.stopRemotePresentation(any())).thenDoNothing()
    }

    // When
    await interactor.onDeclineRequest()

    // Then
    verify(presentationCoordinator).declineResponse()
    verify(walletKitController).stopRemotePresentation(ParameterMatcher { $0 === ownSession })
    verify(walletKitController, never()).stopPresentation()
  }

  func testOnDeviceEngagement_WhenRequestReceivedAndClaimsParsed_ThenReturnsSuccessWithModel() async {
    // Given
    let request = Self.mockPresentationRequest
    let expectedStream: AsyncStream<PresentationState> = AsyncStream { _ in }

    stub(presentationCoordinator) { mock in
      when(mock.getStream()).thenReturn(expectedStream)
    }

    stub(presentationCoordinator) { mock in
      when(mock.initialize()).thenDoNothing()
    }

    stub(presentationCoordinator) { mock in
      when(mock.requestReceived()).thenReturn(request)
    }

    stubRevokedDocumentStatuses(with: ["revokedIdentifier"])

    // When
    let result = await interactor.onDeviceEngagement()

    // Then
    switch result {
      case .success(let model):
        XCTAssertNotNil(model)
      default:
        XCTFail("Expected success but got \(result)")
    }
  }

  func testOnResponsePrepare_WhenADocumentIsNotOnTheConsentScreen_ThenItIsNotInTheResponse() async {
    // Given
    let request = Constants.mockPresentationRequest
    let shown = request.itemSets[0][0]
    let hidden = Self.undisplayable("hidden-doc")
    await stubReceivedRequest(
      PresentationRequest(
        itemSets: [[shown, hidden]],
        relyingParty: request.relyingParty,
        dataRequestInfo: request.dataRequestInfo,
        isTrusted: request.isTrusted,
        overaskedClaims: request.overaskedClaims,
        transactionDataSets: [],
        requestNames: [],
        credentialQueries: []
      )
    )
    stub(presentationCoordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }
    _ = await interactor.onRequestReceived()

    // When
    let state = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: [])

    // Then
    guard case .success(let response) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertNil(response.items["hidden-doc"])
    XCTAssertNotNil(response.items[shown.docId])
  }

  func testOnRequestReceived_WhenThePortraitIsRequested_ThenItsRowIsMarkedAsAPictureOfTheHolder() async {
    // Given
    let request = Constants.mockPresentationRequest
    let element: (String) -> MsoMdocElement = { name in
      .init(
        elementIdentifier: name,
        isOptional: false,
        stringValue: "value",
        docClaim: .init(name: name, dataValue: .string("value"), stringValue: "value"),
        isValid: true
      )
    }
    let portraitRequest = PresentationRequest(
      itemSets: [
        [
          .msoMdoc(
            .init(
              docId: Constants.isoMdlModelId,
              docType: Constants.isoMdlDocType,
              displayName: Constants.isoMdlName,
              nameSpacedElements: [.init(nameSpace: "nameSpace", elements: [element("portrait"), element("family_name")])]
            )
          )
        ]
      ],
      relyingParty: request.relyingParty,
      dataRequestInfo: request.dataRequestInfo,
      isTrusted: request.isTrusted,
      overaskedClaims: request.overaskedClaims,
      transactionDataSets: [],
      requestNames: [],
      credentialQueries: []
    )
    await stubReceivedRequest(portraitRequest)

    // When
    let state = await interactor.onRequestReceived()

    // Then
    guard case .success(let successModel) = state else {
      return XCTFail("Wrong state \(state)")
    }
    let document = successModel.requestDataCombinations.first?.documents.first
    let portraitIds = Set(
      document?.section.listItems.compactMap { item -> String? in
        guard case .primitive(let id, _, _, _, let path, _, _, _)? = item.domainModel, path.last == "portrait" else {
          return nil
        }
        return id
      } ?? []
    )
    XCTAssertEqual(portraitIds.count, 1)
    XCTAssertEqual(document?.userImageItemIds, portraitIds)
  }

  func testOnRequestReceived_WhenCoordinatorReturnsRequest_ThenEmitsSuccessStateWithParsedUiModels() async {
    // Given
    let request = Self.mockPresentationRequest

    let expectedUiModels = Self.mockUiModels()

    stub(presentationCoordinator) { mock in
      when(mock.requestReceived()).thenReturn(request)
    }

    stubRevokedDocumentStatuses(with: [])

    // When
    let state = await interactor.onRequestReceived()

    // Then
    switch state {
    case .success(let successModel):
      XCTAssertEqual(successModel.requestDataCombinations, [.init(documents: expectedUiModels)])
      XCTAssertEqual(successModel.relyingParty, request.relyingParty)
      XCTAssertEqual(successModel.dataRequestInfo, request.dataRequestInfo)
      XCTAssertEqual(successModel.isTrusted, request.isTrusted)
    default:
      XCTFail("Wrong state \(state)")
    }
  }

  func testOnRequestReceived_WhenCoordinatorRequestReceivedThrowsError_ThenReturnsFailureWithThatError() async {
    // Given
    let expectedError = PresentationSessionError.conversionToRequestItemModel

    stub(presentationCoordinator) { mock in
      when(mock.requestReceived()).thenThrow(expectedError)
    }

    stubRevokedDocumentStatuses(with: ["revokedIdentifier"])

    // When
    let state = await interactor.onRequestReceived()

    // Then
    switch state {
    case .failure(let error):
      XCTAssertEqual(
        error.localizedDescription,
        expectedError.localizedDescription
      )
    default:
      XCTFail("Wrong state \(state)")
    }
  }

  func testOnRequestReceived_WhenCoordinatorRequestReceivedThrowsTrustError_ThenReturnsNotSecuredRequest() async {
    // Given
    stub(presentationCoordinator) { mock in
      when(mock.requestReceived())
        .thenThrow(WalletError(description: "verifier not trusted", code: .trustError))
    }

    stubRevokedDocumentStatuses(with: [])

    // When
    let state = await interactor.onRequestReceived()

    // Then
    switch state {
    case .notSecuredRequest:
      XCTAssertTrue(true)
    default:
      XCTFail("Wrong state \(state)")
    }
  }

  func testOnResponsePrepare_WhenCoordinatorSetState_ThenReturnsSuccessWithMappedRequestItemsAndCallsSetState() async {
    // Given
    let expectedRequestItems = Self.mockRequestItems

    await stubReceivedRequest()

    stub(presentationCoordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }

    // When
    let state = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: [])

    // Then
    switch state {
    case .success(let request):
      XCTAssertEqual(request.items, expectedRequestItems)
    default:
      XCTFail("Wrong state \(state)")
    }

    verify(presentationCoordinator).setState(presentationState: any())
  }

  func testOnRequestReceived_WhenTransactionDataCannotBeShownInFull_ThenTheRequestIsDeclined() async {
    // Then
    for transactionData: [String: [PresentationTransactionDataDomain]] in [
      [Constants.isoMdlModelId: [.unavailable]],
      ["another-document": [.qes(.init(credentialIds: [], signatureRequests: []))]]
    ] {
      await stubReceivedRequest(Self.presentationRequest(transactionDataSets: [transactionData], requestNames: ["option-1"]))

      let state = await interactor.onRequestReceived()

      guard case .failure(let error) = state else {
        return XCTFail("Wrong state \(state)")
      }
      XCTAssertEqual(error.localizedDescription, WalletCoreError.transactionDataNotShown.localizedDescription)
    }
  }

  func testOnRequestReceived_WhenTransactionDataIsReadableAndBoundToAShownDocument_ThenTheOptionShowsIt() async throws {
    // Given
    let transaction: PresentationTransactionDataDomain = .qes(.init(credentialIds: ["pid"], signatureRequests: []))
    await stubReceivedRequest(
      Self.presentationRequest(transactionDataSets: [[Constants.isoMdlModelId: [transaction]]], requestNames: ["option-1"])
    )

    // When
    let state = await interactor.onRequestReceived()

    // Then
    guard case .success(let model) = state else {
      return XCTFail("Wrong state \(state)")
    }
    let transactionData = try XCTUnwrap(model.requestDataCombinations.first?.transactionData)
    XCTAssertEqual(transactionData.details.id, "transaction-data:0")
    XCTAssertEqual(
      transactionData.details.listItems.map(\.id),
      [
        "transaction-data:0/framework",
        "transaction-data:0/transaction-0/type",
        "transaction-data:0/transaction-0/query-0"
      ]
    )
  }

  func testOnRequestReceived_WhenAnOptionThatIsNotOfferedCarriesTransactionData_ThenTheOfferedOptionsAreCheckedOnTheirOwn() async {
    // Given
    let request = Constants.mockPresentationRequest
    let revoked = DocElements.sdJwt(.init(docId: "pid-sd", vct: "urn:eudi:pid:1", sdJwtElements: []))
    await stubReceivedRequest(
      PresentationRequest(
        itemSets: [[revoked], request.itemSets[0]],
        relyingParty: request.relyingParty,
        dataRequestInfo: request.dataRequestInfo,
        isTrusted: request.isTrusted,
        overaskedClaims: request.overaskedClaims,
        transactionDataSets: [["pid-sd": [.unavailable]], [:]],
        requestNames: [nil, nil],
        credentialQueries: []
      )
    )
    stubRevokedDocumentStatuses(with: ["pid-sd"])

    // When
    let state = await interactor.onRequestReceived()

    // Then
    guard case .success = state else {
      return XCTFail("Wrong state \(state)")
    }
  }

  func testCanShowTransactionData_WhenEveryEntryIsReadableAndBoundToAShownDocument_ThenIsTrue() {
    // Given
    let sdJwt = DocElements.sdJwt(.init(docId: "pid-sd", vct: "urn:eudi:pid:1", sdJwtElements: []))
    let mdoc = Constants.mockPresentationRequest.itemSets[0][0]
    let readable: [PresentationTransactionDataDomain] = [.qes(.init(credentialIds: [], signatureRequests: []))]

    // Then
    XCTAssertTrue(PresentationInteractorImpl.canShowTransactionData([:], shownDocuments: [mdoc]))
    XCTAssertTrue(PresentationInteractorImpl.canShowTransactionData(["pid-sd": readable], shownDocuments: [sdJwt]))
    XCTAssertFalse(PresentationInteractorImpl.canShowTransactionData(["pid-sd": [.unavailable]], shownDocuments: [sdJwt]))
    XCTAssertTrue(PresentationInteractorImpl.canShowTransactionData([mdoc.docId: readable], shownDocuments: [mdoc]))
    XCTAssertFalse(PresentationInteractorImpl.canShowTransactionData(["elsewhere": readable], shownDocuments: [sdJwt]))
  }

  func testOnResponsePrepare_WhenTheCombinationHasARequestName_ThenTheResponseToSendCarriesIt() async {
    // Given
    await stubReceivedRequest(
      Self.presentationRequest(transactionDataSets: [], requestNames: ["option-1"])
    )

    stub(presentationCoordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }

    // When
    let state = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: [])

    // Then
    switch state {
    case .success(let response):
      XCTAssertEqual(response.items, Self.mockRequestItems)
      XCTAssertEqual(response.requestName, "option-1")
    default:
      XCTFail("Wrong state \(state)")
    }

    let stateCaptor = ArgumentCaptor<PresentationState>()
    verify(presentationCoordinator).setState(presentationState: stateCaptor.capture())
    guard case .responseToSend(let response)? = stateCaptor.value else {
      return XCTFail("Expected a response to send")
    }
    XCTAssertEqual(response.requestName, "option-1")
  }

  func testOnResponsePrepare_WhenTheCombinationIndexIsOutOfRange_ThenReturnsFailureWithConversionError() async {
    // Given
    let expectedError = PresentationSessionError.conversionToRequestItemModel

    await stubReceivedRequest()

    // When
    let state = await interactor.onResponsePrepare(combinationIndex: 1, chosenDocumentIds: [])

    // Then
    switch state {
    case .failure(let error):
      XCTAssertEqual(error.localizedDescription, expectedError.localizedDescription)
    default:
      XCTFail("Wrong state \(state)")
    }
  }

  func testOnSendResponse_WhenCoordinatorStateIsResponseToSend_ThenReturnsSentAndInvokesSendResponse() async {
    // Given
    let presetationState: PresentationState = .responseToSend(Self.mockRequestItems)

    stub(presentationCoordinator) { mock in
      when(mock.getState()).thenReturn(presetationState)
    }

    stub(presentationCoordinator) { mock in
      when(
        mock.sendResponse(
          response: any()
        )
      ).thenDoNothing()
    }

    // When
    let state = await interactor.onSendResponse()

    // Then
    switch state {
    case .sent:
      XCTAssertTrue(true)
    default:
      XCTFail("Wrong state \(state)")
    }

    verify(presentationCoordinator).getState()
    verify(presentationCoordinator).sendResponse(
      response: any()
    )
  }

  func testOnSendResponse_WhenCoordinatorStateIsNotResponseToSend_ThenReturnsFailureWithInvalidStateError() async {
    // Given
    let presetationState: PresentationState = .prepareQr
    let expectedError = PresentationSessionError.invalidState

    stub(presentationCoordinator) { mock in
      when(mock.getState()).thenReturn(presetationState)
    }

    // When
    let state = await interactor.onSendResponse()

    // Then
    switch state {
    case .failure(let error):
      XCTAssertEqual(error.localizedDescription, expectedError.localizedDescription)
    default:
      XCTFail("Wrong state \(state)")
    }

    verify(presentationCoordinator).getState()
  }

  func testOnSendResponse_WhenRetriedAfterFailure_ThenResendsTheSamePreparedResponse() async {
    // Given
    let response = RequestItemsWrapper(dictionary: Self.mockRequestItems, requestName: "selected-option")
    let error = RuntimeError.customError("First send failed")
    stub(presentationCoordinator) { mock in
      when(mock.getState()).thenReturn(.responseToSend(response), .error(error))
      when(mock.sendResponse(response: any())).thenThrow(error).thenDoNothing()
    }

    // When
    let first = await interactor.onSendResponse()
    let retry = await interactor.onSendResponse()

    // Then
    guard case .failure = first, case .sent = retry else {
      return XCTFail("Expected failure followed by a successful retry")
    }
    let responses = ArgumentCaptor<RequestItemConvertible>()
    verify(presentationCoordinator, times(2)).sendResponse(response: responses.capture())
    XCTAssertEqual(responses.allValues.map(\.items), [response.items, response.items])
    XCTAssertEqual(responses.allValues.map(\.requestName), [response.requestName, response.requestName])
  }

  func testOnSendResponse_WhenRetryFails_ThenReturnsTheRetryError() async {
    // Given
    let firstError = RuntimeError.customError("First send failed")
    let retryError = RuntimeError.customError("Retry failed")
    stub(presentationCoordinator) { mock in
      when(mock.getState()).thenReturn(.responseToSend(Self.mockRequestItems), .error(firstError))
      when(mock.sendResponse(response: any())).thenThrow(firstError, retryError)
    }

    // When
    _ = await interactor.onSendResponse()
    let retry = await interactor.onSendResponse()

    // Then
    guard case .failure(let error) = retry else {
      return XCTFail("Expected the retry to fail")
    }
    XCTAssertEqual(error.localizedDescription, retryError.localizedDescription)
    verify(presentationCoordinator, times(2)).sendResponse(response: any())
  }

  func testOnSendResponse_WhenErrorHasNoPreparedResponse_ThenSendsNothing() async {
    // Given
    stub(presentationCoordinator) { mock in
      when(mock.getState()).thenReturn(.error(RuntimeError.genericError))
      when(mock.sendResponse(response: any())).thenDoNothing()
    }

    // When
    let first = await interactor.onSendResponse()
    let retry = await interactor.onSendResponse()

    // Then
    guard case .failure = first, case .failure(let error) = retry else {
      return XCTFail("Expected both attempts to be refused")
    }
    XCTAssertEqual(error.localizedDescription, PresentationSessionError.invalidState.localizedDescription)
    verify(presentationCoordinator, never()).sendResponse(response: any())
  }

  func testOnSendResponse_WhenTheResponseWasSent_ThenSendsNothingAgain() async {
    // Given
    stub(presentationCoordinator) { mock in
      when(mock.getState()).thenReturn(.responseToSend(Self.mockRequestItems))
      when(mock.sendResponse(response: any())).thenDoNothing()
    }

    // When
    let first = await interactor.onSendResponse()
    let repeated = await interactor.onSendResponse()

    // Then
    guard case .sent = first, case .failure = repeated else {
      return XCTFail("Expected one successful send")
    }
    verify(presentationCoordinator).sendResponse(response: any())
  }

  func testOnSendResponse_WhenPresentationStoppedAfterFailure_ThenSendsNothingAgain() async {
    // Given
    let error = RuntimeError.genericError
    stub(presentationCoordinator) { mock in
      when(mock.getState()).thenReturn(.responseToSend(Self.mockRequestItems), .error(error))
      when(mock.sendResponse(response: any())).thenThrow(error)
    }
    stub(walletKitController) { mock in
      when(mock.stopRemotePresentation(any())).thenDoNothing()
    }

    // When
    _ = await interactor.onSendResponse()
    await interactor.stopPresentation()
    let retry = await interactor.onSendResponse()

    // Then
    guard case .failure(let failure) = retry else {
      return XCTFail("Expected the stopped presentation to refuse the retry")
    }
    XCTAssertEqual(failure.localizedDescription, PresentationSessionError.invalidState.localizedDescription)
    verify(presentationCoordinator).sendResponse(response: any())
  }

  func testOnSendResponse_WhenCallsOverlap_ThenSendsOneResponse() async {
    // Given
    let readStarted = expectation(description: "First state read started")
    let sendStarted = expectation(description: "Response send started")
    let readGate = AsyncGate()
    let sendGate = AsyncGate()
    let reads = OSAllocatedUnfairLock(initialState: 0)
    let sends = OSAllocatedUnfairLock(initialState: 0)
    let coordinator = StubRemoteSessionCoordinator(
      state: .responseToSend(Self.mockRequestItems),
      onReadState: {
        let isFirstRead = reads.withLock {
          $0 += 1
          return $0 == 1
        }
        if isFirstRead {
          readStarted.fulfill()
          await readGate.wait()
        }
        return .responseToSend(Self.mockRequestItems)
      },
      onSend: { _ in
        let isFirstSend = sends.withLock {
          $0 += 1
          return $0 == 1
        }
        if isFirstSend {
          sendStarted.fulfill()
          await sendGate.wait()
        }
      }
    )
    let interactor = PresentationInteractorImpl(
      with: coordinator,
      and: walletKitController,
      configUiLogic: configUiLogic
    )
    let first = Task { await interactor.onSendResponse() }
    guard await XCTWaiter.fulfillment(of: [readStarted], timeout: 3) == .completed else {
      await readGate.open()
      await sendGate.open()
      _ = await first.value
      return XCTFail("The first state read did not start")
    }

    // When
    let second = Task { await interactor.onSendResponse() }
    guard await XCTWaiter.fulfillment(of: [sendStarted], timeout: 3) == .completed else {
      await readGate.open()
      await sendGate.open()
      _ = await (first.value, second.value)
      return XCTFail("The send did not start")
    }
    await readGate.open()
    let firstResult = await first.value
    let thirdResult = await interactor.onSendResponse()
    await sendGate.open()
    let secondResult = await second.value

    // Then
    guard case .failure = firstResult, case .sent = secondResult, case .failure = thirdResult else {
      return XCTFail("Expected only the first call to reach the sender to succeed")
    }
    XCTAssertEqual(sends.withLock { $0 }, 1)
  }

  func testOnSendResponse_WhenTheSendFailsAfterStop_ThenCannotRetry() async {
    // Given
    let sendStarted = expectation(description: "Response send started")
    let gate = AsyncGate()
    let sends = OSAllocatedUnfairLock(initialState: 0)
    let coordinator = StubRemoteSessionCoordinator(state: .responseToSend(Self.mockRequestItems)) { _ in
      let isFirstSend = sends.withLock {
        $0 += 1
        return $0 == 1
      }
      if isFirstSend {
        sendStarted.fulfill()
        await gate.wait()
      }
      throw RuntimeError.genericError
    }
    let interactor = PresentationInteractorImpl(
      with: coordinator,
      and: walletKitController,
      configUiLogic: configUiLogic
    )
    stub(walletKitController) { mock in
      when(mock.stopRemotePresentation(any())).thenDoNothing()
    }
    let sending = Task { await interactor.onSendResponse() }
    await fulfillment(of: [sendStarted], timeout: 1)

    // When
    await interactor.stopPresentation()
    await gate.open()
    _ = await sending.value
    let retry = await interactor.onSendResponse()

    // Then
    guard case .failure(let error) = retry else {
      return XCTFail("Expected the stopped presentation to refuse the retry")
    }
    XCTAssertEqual(error.localizedDescription, PresentationSessionError.invalidState.localizedDescription)
    XCTAssertEqual(sends.withLock { $0 }, 1)
  }

  func testOnRequestReceived_WhenAllDocumentsRevoked_ThenReturnsSuccessWithNoCombinations() async {
    // Given
    let mockResponse = Self.mockPresentationRequest
    let allDocIds = mockResponse.itemSets.flatMap { $0 }.map { $0.docId }

    stub(presentationCoordinator) { mock in
      when(mock.requestReceived()).thenReturn(mockResponse)
    }
    stub(walletKitController) { mock in
      when(mock.fetchRevokedDocumentStatuses()).thenReturn(Self.statuses(allDocIds, as: .revoked))
    }

    // When
    let result = await interactor.onRequestReceived()

    // Then
    switch result {
    case .success(let model):
      XCTAssertTrue(model.requestDataCombinations.isEmpty)
    default:
      XCTFail("Expected success, got \(result)")
    }
  }

  func testOnRequestReceived_WhenAnOptionHoldsARevokedDocument_ThenTheWholeOptionIsLeftOut() async {
    // Given
    let request = Constants.mockPresentationRequest
    let shown = request.itemSets[0][0]
    let revoked = DocElements.sdJwt(.init(docId: "pid-sd", vct: "urn:eudi:pid:1", sdJwtElements: []))
    stub(presentationCoordinator) { mock in
      when(mock.requestReceived()).thenReturn(
        PresentationRequest(
          itemSets: [[revoked, shown], [shown]],
          relyingParty: request.relyingParty,
          dataRequestInfo: request.dataRequestInfo,
          isTrusted: request.isTrusted,
          overaskedClaims: request.overaskedClaims,
          transactionDataSets: [],
          requestNames: ["option-with-revoked", "option-valid"],
          credentialQueries: []
        )
      )
      when(mock.setState(presentationState: any())).thenDoNothing()
    }
    stubRevokedDocumentStatuses(with: ["pid-sd"])

    // When
    let result = await interactor.onRequestReceived()
    let state = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: [])

    // Then
    guard case .success(let model) = result else {
      return XCTFail("Expected success, got \(result)")
    }
    XCTAssertEqual(model.requestDataCombinations.count, 1)
    guard case .success(let response) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(response.items, Self.mockRequestItems)
    XCTAssertEqual(response.requestName, "option-valid")
  }

  func testOnRequestReceived_WhenAnOptionWithARevokedDocumentHasTransactionData_ThenTheOtherKeepsItsOwn() async throws {
    // Given
    let request = Constants.mockPresentationRequest
    let shown = request.itemSets[0][0]
    let revoked = DocElements.sdJwt(.init(docId: "pid-sd", vct: "urn:eudi:pid:1", sdJwtElements: []))
    let transaction: PresentationTransactionDataDomain = .qes(.init(credentialIds: ["pid"], signatureRequests: []))
    stub(presentationCoordinator) { mock in
      when(mock.requestReceived()).thenReturn(
        PresentationRequest(
          itemSets: [[revoked, shown], [shown]],
          relyingParty: request.relyingParty,
          dataRequestInfo: request.dataRequestInfo,
          isTrusted: request.isTrusted,
          overaskedClaims: request.overaskedClaims,
          transactionDataSets: [["pid-sd": [.unavailable]], [Constants.isoMdlModelId: [transaction]]],
          requestNames: [nil, nil],
          credentialQueries: []
        )
      )
    }
    stubRevokedDocumentStatuses(with: ["pid-sd"])

    // When
    let state = await interactor.onRequestReceived()

    // Then
    guard case .success(let model) = state else {
      return XCTFail("Expected success, got \(state)")
    }
    XCTAssertEqual(model.requestDataCombinations.count, 1)
    let transactionData = try XCTUnwrap(model.requestDataCombinations.first?.transactionData)
    XCTAssertEqual(transactionData.details.id, "transaction-data:1")
  }

  func testOnRequestReceived_WhenTheRevocationRecordsCannotBeRead_ThenFails() async {
    // Given
    stub(presentationCoordinator) { mock in
      when(mock.requestReceived()).thenReturn(Self.mockPresentationRequest)
    }
    stub(walletKitController) { mock in
      when(mock.fetchRevokedDocumentStatuses()).thenThrow(RuntimeError.genericError)
    }

    // When
    let result = await interactor.onRequestReceived()

    // Then
    switch result {
    case .failure:
      break
    default:
      XCTFail("Expected failure, got \(result)")
    }
  }

  func testOnRequestReceived_WhenTheDocumentIsSuspendedOrUnrecognised_ThenItIsLeftOut() async {
    // Given
    let docIds = Self.mockPresentationRequest.itemSets.flatMap { $0 }.map(\.docId)
    stub(presentationCoordinator) { mock in
      when(mock.requestReceived()).thenReturn(Self.mockPresentationRequest)
    }

    // Then
    for status in [DocumentRevocationStatus.suspended, .unrecognised] {
      stubRevokedDocumentStatuses(with: docIds, as: status)

      let result = await interactor.onRequestReceived()

      switch result {
      case .success(let model):
        XCTAssertTrue(model.requestDataCombinations.isEmpty, "\(status)")
      default:
        XCTFail("Expected success for \(status), got \(result)")
      }
    }
  }

  func testOnRequestReceived_WhenAMultipleQueryHasTwoMatches_ThenTheUserChoosesWhichToShare() async {
    // Given
    await stubReceivedRequest(Self.pidChoiceRequest())

    // When
    let state = await interactor.onRequestReceived()

    // Then
    guard case .success(let model) = state else {
      return XCTFail("Wrong state \(state)")
    }
    let documents = model.requestDataCombinations.first?.documents ?? []
    XCTAssertEqual(documents.map(\.section.id), ["pid-1", "pid-2"])
    XCTAssertEqual(documents.map(\.isChosen), [false, false])
    XCTAssertEqual(documents.map(\.queryIds), [["pid"], ["pid"]])
  }

  func testOnRequestReceived_WhenASingleQueryIsGivenTwoDocuments_ThenThatOptionIsLeftOut() async {
    // Given
    let single = PresentationCredentialQueriesDomain(
      queryIdsByDocumentId: ["pid-1": ["pid"], "pid-2": ["pid"]],
      multipleQueryIds: []
    )
    await stubReceivedRequest(
      Self.presentationRequest(
        itemSets: [[Self.pid("pid-1"), Self.pid("pid-2")], [Self.pid("pid-1")]],
        transactionDataSets: [],
        requestNames: ["option-refused", "option-valid"],
        credentialQueries: [single, single]
      )
    )
    stub(presentationCoordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }

    // When
    let result = await interactor.onRequestReceived()
    let state = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: [])

    // Then
    guard case .success(let model) = result else {
      return XCTFail("Wrong state \(result)")
    }
    XCTAssertEqual(model.requestDataCombinations.count, 1)
    XCTAssertEqual(model.requestDataCombinations.first?.documents.map(\.isChosen), [nil])
    guard case .success(let response) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(response.requestName, "option-valid")
  }

  func testOnResponsePrepare_WhenAnEarlierOptionIsLeftOut_ThenTheChoiceAppliesToTheOfferedOption() async {
    // Given
    let single = PresentationCredentialQueriesDomain(
      queryIdsByDocumentId: ["pid-1": ["pid"], "pid-2": ["pid"]],
      multipleQueryIds: []
    )
    await stubReceivedRequest(
      Self.presentationRequest(
        itemSets: [[Self.pid("pid-1"), Self.pid("pid-2")], [Self.pid("pid-1"), Self.pid("pid-2")]],
        transactionDataSets: [],
        requestNames: ["option-refused", "option-choice"],
        credentialQueries: [single, Self.pidQueries]
      )
    )
    stub(presentationCoordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }

    // When
    let state = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: ["pid-1"])

    // Then
    guard case .success(let response) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(Set(response.items.keys), ["pid-1"])
    XCTAssertEqual(response.requestName, "option-choice")
  }

  /// The other match stays optional: the query keeps the match with the transaction data.
  func testOnRequestReceived_WhenAMatchCarriesTransactionData_ThenItIsAlwaysShared() async {
    // Given
    let readable: [PresentationTransactionDataDomain] = [.qes(.init(credentialIds: [], signatureRequests: []))]
    await stubReceivedRequest(Self.pidChoiceRequest(transactionDataSets: [["pid-1": readable]]))

    // When
    let state = await interactor.onRequestReceived()

    // Then
    guard case .success(let model) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(model.requestDataCombinations.first?.documents.map(\.isChosen), [nil, false])
  }

  func testOnResponsePrepare_WhenOneOfTwoMatchesIsChosen_ThenOnlyThatOneIsSent() async {
    // Given
    await stubReceivedRequest(Self.pidChoiceRequest())
    stub(presentationCoordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }

    // When
    let state = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: ["pid-2"])

    // Then
    guard case .success(let response) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(Set(response.items.keys), ["pid-2"])
    XCTAssertEqual(response.requestName, "option-1")
  }

  func testOnResponsePrepare_WhenAMultipleQueryAsksForNoClaims_ThenOnlyTheChosenDocumentIsSent() async {
    // Given
    await stubReceivedRequest(
      Self.presentationRequest(
        itemSets: [[Self.pidWithoutClaims("pid-1"), Self.pidWithoutClaims("pid-2")]],
        transactionDataSets: [],
        requestNames: ["option-1"],
        credentialQueries: [Self.pidQueries]
      )
    )
    stub(presentationCoordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }

    // When
    let withoutChoice = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: [])
    let withChoice = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: ["pid-2"])

    // Then
    guard case .failure = withoutChoice else {
      return XCTFail("Wrong state \(withoutChoice)")
    }
    guard case .success(let response) = withChoice else {
      return XCTFail("Wrong state \(withChoice)")
    }
    XCTAssertEqual(Set(response.items.keys), ["pid-2"])
  }

  func testOnResponsePrepare_WhenNoMatchOfAMultipleQueryIsChosen_ThenFailsWithoutAResponse() async {
    // Given
    let mdl = Constants.mockPresentationRequest.itemSets[0][0]
    await stubReceivedRequest(
      Self.presentationRequest(
        itemSets: [[Self.pid("pid-1"), Self.pid("pid-2"), mdl]],
        transactionDataSets: [],
        requestNames: ["option-1"],
        credentialQueries: [
          .init(
            queryIdsByDocumentId: ["pid-1": ["pid"], "pid-2": ["pid"], mdl.docId: ["mdl"]],
            multipleQueryIds: ["pid"]
          )
        ]
      )
    )
    stub(presentationCoordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }

    // When
    let state = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: [])

    // Then
    guard case .failure(let error) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(
      error.localizedDescription,
      PresentationSessionError.conversionToRequestItemModel.localizedDescription
    )
    verify(presentationCoordinator, never()).setState(presentationState: any())
  }

  func testOnRequestReceived_WhenOneOfThreeMatchesIsBlocked_ThenTheUserChoosesAmongTheOthers() async {
    // Given
    stubRequest(
      Self.presentationRequest(
        itemSets: [[Self.pid("pid-1"), Self.pid("pid-2"), Self.pid("pid-3")]],
        transactionDataSets: [],
        requestNames: ["option-1"],
        credentialQueries: [
          .init(
            queryIdsByDocumentId: ["pid-1": ["pid"], "pid-2": ["pid"], "pid-3": ["pid"]],
            multipleQueryIds: ["pid"]
          )
        ]
      ),
      blocking: ["pid-1"]
    )

    // When
    let state = await interactor.onRequestReceived()

    // Then
    guard case .success(let model) = state else {
      return XCTFail("Wrong state \(state)")
    }
    let documents = model.requestDataCombinations.first?.documents ?? []
    XCTAssertEqual(documents.map(\.section.id), ["pid-2", "pid-3"])
    XCTAssertEqual(documents.map(\.isChosen), [false, false])
  }

  func testOnRequestReceived_WhenOneOfTwoMatchesIsBlocked_ThenTheOtherIsSharedWithoutAChoice() async {
    // Given
    stubRequest(Self.pidChoiceRequest(), blocking: ["pid-1"])

    // When
    let result = await interactor.onRequestReceived()
    let state = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: [])

    // Then
    guard case .success(let model) = result else {
      return XCTFail("Wrong state \(result)")
    }
    XCTAssertEqual(model.requestDataCombinations.first?.documents.map(\.isChosen), [nil])
    guard case .success(let response) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(Set(response.items.keys), ["pid-2"])
    XCTAssertEqual(response.requestName, "option-1")
  }

  func testOnRequestReceived_WhenAMatchIsBlockedAndAnotherCarriesTransactionData_ThenTheRestStaysChoosable() async {
    // Given
    let readable: [PresentationTransactionDataDomain] = [.qes(.init(credentialIds: [], signatureRequests: []))]
    stubRequest(
      Self.presentationRequest(
        itemSets: [[Self.pid("pid-1"), Self.pid("pid-2"), Self.pid("pid-3")]],
        transactionDataSets: [["pid-2": readable]],
        requestNames: ["option-1"],
        credentialQueries: [
          .init(
            queryIdsByDocumentId: ["pid-1": ["pid"], "pid-2": ["pid"], "pid-3": ["pid"]],
            multipleQueryIds: ["pid"]
          )
        ]
      ),
      blocking: ["pid-1"]
    )

    // When
    let state = await interactor.onRequestReceived()

    // Then
    guard case .success(let model) = state else {
      return XCTFail("Wrong state \(state)")
    }
    let combination = model.requestDataCombinations.first
    XCTAssertEqual(combination?.documents.map(\.section.id), ["pid-2", "pid-3"])
    XCTAssertEqual(combination?.documents.map(\.isChosen), [nil, false])
    XCTAssertNotNil(combination?.transactionData)
  }

  func testOnRequestReceived_WhenAQueryHasNoMatchTheScreenCanShow_ThenTheOptionIsLeftOut() async {
    // Given
    let mdl = Constants.mockPresentationRequest.itemSets[0][0]
    let undisplayable = Self.undisplayable("pid-1")
    await stubReceivedRequest(
      Self.presentationRequest(
        itemSets: [[undisplayable, mdl], [mdl]],
        transactionDataSets: [],
        requestNames: ["option-pid-and-mdl", "option-mdl"],
        credentialQueries: [
          .init(queryIdsByDocumentId: ["pid-1": ["pid"], mdl.docId: ["mdl"]], multipleQueryIds: ["pid"]),
          .init(queryIdsByDocumentId: [mdl.docId: ["mdl"]])
        ]
      )
    )
    stub(presentationCoordinator) { mock in
      when(mock.setState(presentationState: any())).thenDoNothing()
    }

    // When
    let result = await interactor.onRequestReceived()
    let state = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: [])

    // Then
    guard case .success(let model) = result else {
      return XCTFail("Wrong state \(result)")
    }
    XCTAssertEqual(model.requestDataCombinations.count, 1)
    guard case .success(let response) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertEqual(response.requestName, "option-mdl")
  }

  func testOnRequestReceived_WhenTheRequestAsksForNoClaims_ThenTheDocumentIsOfferedWithoutRows() async {
    // Given
    for document in [Self.pidWithoutClaims("pid-1"), Self.sdJwtPidWithoutClaims("pid-1")] {
      stubRequest(
        Self.presentationRequest(itemSets: [[document]], transactionDataSets: [], requestNames: ["option-1"]),
        blocking: []
      )

      // When
      let result = await interactor.onRequestReceived()
      let state = await interactor.onResponsePrepare(combinationIndex: 0, chosenDocumentIds: [])

      // Then
      guard case .success(let model) = result else {
        return XCTFail("Wrong state \(result)")
      }
      let documents = model.requestDataCombinations.first?.documents
      XCTAssertEqual(documents?.map(\.section.title), ["PID"])
      XCTAssertEqual(documents?.map(\.section.listItems.isEmpty), [true])
      guard case .success(let response) = state else {
        return XCTFail("Wrong state \(state)")
      }
      XCTAssertEqual(response.items["pid-1"]?.values.flatMap { $0 }.isEmpty, true)
      XCTAssertEqual(response.requestName, "option-1")
    }
  }

  func testOnRequestReceived_WhenOneQueryAsksForClaimsAndAnotherForNone_ThenBothDocumentsAreOffered() async {
    // Given
    stubRequest(
      Self.presentationRequest(
        itemSets: [[Self.pid("pid-1"), Self.sdJwtPidWithoutClaims("pid-2")]],
        transactionDataSets: [],
        requestNames: ["option-1"],
        credentialQueries: [.init(queryIdsByDocumentId: ["pid-1": ["mdoc"], "pid-2": ["sd-jwt"]])]
      ),
      blocking: []
    )

    // When
    let result = await interactor.onRequestReceived()

    // Then
    guard case .success(let model) = result else {
      return XCTFail("Wrong state \(result)")
    }
    let documents = model.requestDataCombinations.first?.documents
    XCTAssertEqual(documents?.map(\.section.id), ["pid-1", "pid-2"])
    XCTAssertEqual(documents?.map(\.section.listItems.isEmpty), [false, true])
  }

  func testOnRequestReceived_WhenTheRequestAsksForNoClaimsAndCarriesTransactionData_ThenTheOptionShowsIt() async {
    // Given
    let readable: [PresentationTransactionDataDomain] = [.qes(.init(credentialIds: [], signatureRequests: []))]
    stubRequest(
      Self.presentationRequest(
        itemSets: [[Self.sdJwtPidWithoutClaims("pid-1")]],
        transactionDataSets: [["pid-1": readable]],
        requestNames: ["option-1"]
      ),
      blocking: []
    )

    // When
    let result = await interactor.onRequestReceived()

    // Then
    guard case .success(let model) = result else {
      return XCTFail("Wrong state \(result)")
    }
    XCTAssertEqual(model.requestDataCombinations.first?.documents.map(\.section.id), ["pid-1"])
    XCTAssertNotNil(model.requestDataCombinations.first?.transactionData)
  }

  func testOnRequestReceived_WhenTheRequestAsksForNoClaimsAndTheDocumentIsRevoked_ThenItIsNotOffered() async {
    // Given
    stubRequest(
      Self.presentationRequest(
        itemSets: [[Self.pidWithoutClaims("pid-1")]],
        transactionDataSets: [],
        requestNames: ["option-1"]
      ),
      blocking: ["pid-1"]
    )

    // When
    let result = await interactor.onRequestReceived()

    // Then
    guard case .success(let model) = result else {
      return XCTFail("Wrong state \(result)")
    }
    XCTAssertTrue(model.requestDataCombinations.isEmpty)
  }

  func testOnRequestReceived_WhenTheBlockedMatchCarriesTransactionData_ThenTheOptionIsLeftOut() async {
    // Given
    let readable: [PresentationTransactionDataDomain] = [.qes(.init(credentialIds: [], signatureRequests: []))]
    stubRequest(Self.pidChoiceRequest(transactionDataSets: [["pid-1": readable]]), blocking: ["pid-1"])

    // When
    let state = await interactor.onRequestReceived()

    // Then
    guard case .success(let model) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertTrue(model.requestDataCombinations.isEmpty)
  }

  func testOnRequestReceived_WhenTheBlockedDocumentIsTheOnlyMatchOfItsQuery_ThenTheOptionIsLeftOut() async {
    // Given
    let mdl = Constants.mockPresentationRequest.itemSets[0][0]
    stubRequest(
      Self.presentationRequest(
        itemSets: [[Self.pid("pid-1"), Self.pid("pid-2"), mdl]],
        transactionDataSets: [],
        requestNames: ["option-1"],
        credentialQueries: [
          .init(
            queryIdsByDocumentId: ["pid-1": ["pid"], "pid-2": ["pid"], mdl.docId: ["mdl"]],
            multipleQueryIds: ["pid"]
          )
        ]
      ),
      blocking: [mdl.docId]
    )

    // When
    let state = await interactor.onRequestReceived()

    // Then
    guard case .success(let model) = state else {
      return XCTFail("Wrong state \(state)")
    }
    XCTAssertTrue(model.requestDataCombinations.isEmpty)
  }
}

private extension TestPresentationInteractor {

  static let mockPresentationRequest = Constants.mockPresentationRequest

  /// The queries of `pidChoiceRequest()`: `pid`, which accepts more than one document, answered by `pid-1` and `pid-2`.
  static let pidQueries = PresentationCredentialQueriesDomain(
    queryIdsByDocumentId: ["pid-1": ["pid"], "pid-2": ["pid"]],
    multipleQueryIds: ["pid"]
  )

  /// A PID mdoc under `documentId` that discloses its family name.
  static func pid(_ documentId: String) -> DocElements {
    .msoMdoc(
      .init(
        docId: documentId,
        docType: "eu.europa.ec.eudi.pid.1",
        displayName: "PID",
        nameSpacedElements: [
          .init(
            nameSpace: "eu.europa.ec.eudi.pid.1",
            elements: [
              .init(
                elementIdentifier: "family_name",
                isOptional: false,
                stringValue: "Doe",
                docClaim: .init(name: "family_name", dataValue: .string("Doe"), stringValue: "Doe"),
                isValid: true
              )
            ]
          )
        ]
      )
    )
  }

  /// A PID in the mdoc format of which the request names only the type.
  static func pidWithoutClaims(_ documentId: String) -> DocElements {
    .msoMdoc(.init(docId: documentId, docType: "eu.europa.ec.eudi.pid.1", displayName: "PID", nameSpacedElements: []))
  }

  /// A PID in the SD-JWT VC format of which the request names only the type.
  static func sdJwtPidWithoutClaims(_ documentId: String) -> DocElements {
    .sdJwt(.init(docId: documentId, vct: "urn:eudi:pid:1", displayName: "PID", sdJwtElements: []))
  }

  /// A PID whose one requested element the document does not have, so the consent screen has nothing to show for it.
  static func undisplayable(_ documentId: String) -> DocElements {
    .msoMdoc(
      .init(
        docId: documentId,
        docType: "eu.europa.ec.eudi.pid.1",
        displayName: "PID",
        nameSpacedElements: [
          .init(
            nameSpace: "eu.europa.ec.eudi.pid.1",
            elements: [
              .init(elementIdentifier: "family_name", isOptional: false, stringValue: nil, docClaim: nil, isValid: false)
            ]
          )
        ]
      )
    )
  }

  /// A request whose one option, `option-1`, answers `pid` with two PIDs, `pid-1` and `pid-2`.
  static func pidChoiceRequest(
    transactionDataSets: [[String: [PresentationTransactionDataDomain]]] = []
  ) -> PresentationRequest {
    presentationRequest(
      itemSets: [[pid("pid-1"), pid("pid-2")]],
      transactionDataSets: transactionDataSets,
      requestNames: ["option-1"],
      credentialQueries: [pidQueries]
    )
  }

  static func presentationRequest(
    itemSets: [[DocElements]] = Constants.mockPresentationRequest.itemSets,
    transactionDataSets: [[String: [PresentationTransactionDataDomain]]],
    requestNames: [String?],
    credentialQueries: [PresentationCredentialQueriesDomain] = []
  ) -> PresentationRequest {
    let request = Constants.mockPresentationRequest
    return PresentationRequest(
      itemSets: itemSets,
      relyingParty: request.relyingParty,
      dataRequestInfo: request.dataRequestInfo,
      isTrusted: request.isTrusted,
      overaskedClaims: request.overaskedClaims,
      transactionDataSets: transactionDataSets,
      requestNames: requestNames,
      credentialQueries: credentialQueries
    )
  }

  static func mockUiModels() -> [RequestDataUiModel] {
    let claim = DocumentElementClaim.primitive(
      id: Constants.randomIdentifier,
      title: "elementIdentifier",
      documentId: Constants.isoMdlModelId,
      nameSpace: "nameSpace",
      path: ["nameSpace", "elementIdentifier"],
      type: .mdoc,
      value: .string("value"),
      status: .available(isRequired: false)
    )
    return [
      RequestDataUiModel(
        section: .init(
          id: Constants.isoMdlModelId,
          title: Constants.isoMdlName,
          listItems: [
            .single(
              .init(
                collapsed: .init(
                  mainContent: .text(.custom("value")),
                  overlineText: .custom("elementIdentifier"),
                  isEnable: true,
                  trailingContent: .empty
                ),
                domainModel: claim
              )
            )
          ]
        )
      )
    ]
  }

  static let mockRequestItems = [
    Constants.isoMdlModelId: [
      "nameSpace": [
        RequestItem(elementPath: ["elementIdentifier"])
      ]
    ]
  ]

  func stubReceivedRequest(_ request: PresentationRequest = TestPresentationInteractor.mockPresentationRequest) async {
    stub(presentationCoordinator) { mock in
      when(mock.requestReceived()).thenReturn(request)
    }
    stubRevokedDocumentStatuses(with: [])
    _ = await interactor.onRequestReceived()
  }

  /// Stubs `request` with `blocking` recorded as revoked, without reading it yet.
  func stubRequest(_ request: PresentationRequest, blocking documentIds: [String]) {
    stub(presentationCoordinator) { mock in
      when(mock.requestReceived()).thenReturn(request)
      when(mock.setState(presentationState: any())).thenDoNothing()
    }
    stubRevokedDocumentStatuses(with: documentIds)
  }

  func stubRevokedDocumentStatuses(with documentIds: [String], as status: DocumentRevocationStatus = .revoked) {
    stub(walletKitController) { mock in
      when(mock.fetchRevokedDocumentStatuses()).thenReturn(Self.statuses(documentIds, as: status))
    }
  }

  static func statuses(_ documentIds: [String], as status: DocumentRevocationStatus) -> [String: DocumentRevocationStatus] {
    Dictionary(documentIds.map { ($0, status) }, uniquingKeysWith: { first, _ in first })
  }
}
