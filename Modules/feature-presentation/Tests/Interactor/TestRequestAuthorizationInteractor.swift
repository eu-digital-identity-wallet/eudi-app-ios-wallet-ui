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
import logic_business
@testable import logic_core
@testable import feature_common
@testable import feature_presentation
@testable import logic_test
@testable import feature_test

/// The rules of the document provider extension's sheet: what a request may be answered with, and what its history entry
/// says.
final class TestRequestAuthorizationInteractor: EudiTest {

  private let request = MockDocumentProviderRequest()
  private let walletKitController = MockWalletKitController()
  private let configUiLogic = MockConfigUiLogic(themeConfiguration: .default)
  private let prefsController = MockPrefsController()

  func testLoadRequestData_WhenADocumentMatches_ThenOffersItToTheWebsiteAsNotVerified() async throws {
    // Given
    let interactor = makeInteractor(documents: [Constants.requestedPid(id: "pid", claimNames: ["family_name", "portrait"])])

    // When
    let model = try await interactor.loadRequestData(request: request)

    // Then
    XCTAssertEqual(model.issuerName, "https://verifier.example")
    XCTAssertFalse(model.isRelyingPartyVerified)
    XCTAssertEqual(model.authorityKeyIdentifier, [1, 2])
    let documents = model.options.flatMap(\.documents)
    XCTAssertEqual(model.options.count, 1)
    XCTAssertEqual(documents.map(\.id), ["pid"])
    XCTAssertEqual(documents.map(\.name), ["PID"])
    XCTAssertEqual(documents.flatMap(\.requestedElements).compactMap(title(of:)), ["family_name", "portrait"])
    XCTAssertEqual(model.options.map(\.selection.documentIds), [["pid"]])
    XCTAssertEqual(model.options.map(\.requestsUserImage), [true])
    verify(request, never()).completeTransaction(reasonOfNoncompletion: any())
  }

  func testLoadRequestData_WhenTheRequestNamesNoWebsite_ThenShowsTheGenericName() async throws {
    // Given
    let interactor = makeInteractor(documents: [Constants.requestedPid(id: "pid")], websiteOrigin: nil)

    // When
    let model = try await interactor.loadRequestData(request: request)

    // Then
    XCTAssertEqual(model.issuerName, LocalizableStringKey.unknownVerifier.toString)
  }

  func testLoadRequestData_WhenTwoDocumentsOfAKindMatch_ThenEachOptionSendsOnlyItsOwn() async throws {
    // Given
    let interactor = makeInteractor(
      documents: [Constants.requestedPid(id: "first", claimNames: ["portrait"]), Constants.requestedPid(id: "second")]
    )

    // When
    let model = try await interactor.loadRequestData(request: request)

    // Then
    XCTAssertEqual(model.options.map(\.selection.documentIds), [["first"], ["second"]])
    XCTAssertEqual(model.options.map(\.requestsUserImage), [true, false])
  }

  func testLoadRequestData_WhenOneOfTwoDocumentsIsRevoked_ThenOffersTheOther() async throws {
    // Given
    let interactor = makeInteractor(
      documents: [Constants.requestedPid(id: "first"), Constants.requestedPid(id: "second")],
      revoked: ["first": .revoked]
    )

    // When
    let model = try await interactor.loadRequestData(request: request)

    // Then
    XCTAssertEqual(model.options.map(\.selection.documentIds), [["second"]])
  }

  func testLoadRequestData_WhenTheUserTurnedTheOfferingOff_ThenDeclinesAndRecordsWhy() async {
    // Given
    let interactor = makeInteractor(documents: [Constants.requestedPid(id: "pid")], isOffering: false)

    // When
    let error = await thrownError { _ = try await interactor.loadRequestData(request: self.request) }

    // Then
    XCTAssertEqual(error as? WalletCoreError, .documentOfferingDisabled)
    verifyRecorded(reason: WalletCoreError.documentOfferingDisabled.localizedDescription)
  }

  func testLoadRequestData_WhenEveryDocumentIsRevoked_ThenDeclinesAndRecordsWhy() async {
    // Given
    let interactor = makeInteractor(documents: [Constants.requestedPid(id: "pid")], revoked: ["pid": .suspended])

    // When
    let error = await thrownError { _ = try await interactor.loadRequestData(request: self.request) }

    // Then
    XCTAssertEqual(error as? WalletCoreError, .documentBlocked)
    verifyRecorded(reason: WalletCoreError.documentBlocked.localizedDescription)
  }

  func testLoadRequestData_WhenTheRevocationRecordsCannotBeRead_ThenDeclinesAndRecordsWhy() async {
    // Given
    let interactor = makeInteractor(documents: [Constants.requestedPid(id: "pid")])
    stub(walletKitController) { mock in
      when(mock.fetchRevokedDocumentStatuses()).thenThrow(WalletCoreError.unableFetchDocuments)
    }

    // When
    let error = await thrownError { _ = try await interactor.loadRequestData(request: self.request) }

    // Then
    XCTAssertEqual(error as? WalletCoreError, .unableFetchDocuments)
    verifyRecorded(reason: WalletCoreError.unableFetchDocuments.localizedDescription)
  }

  func testLoadRequestData_WhenTheRequestCannotBeRead_ThenRecordsWhy() async {
    // Given
    let interactor = makeInteractor()
    stubUnreadableRequest()

    // When
    let error = await thrownError { _ = try await interactor.loadRequestData(request: self.request) }

    // Then
    XCTAssertEqual(error as? WalletCoreError, .unableToPresentAndShare)
    verifyRecorded(reason: WalletCoreError.unableToPresentAndShare.localizedDescription)
  }

  func testCancelRequest_WhenTheRequestCouldNotBeRead_ThenTheRecordedReasonStays() async {
    // Given
    let interactor = makeInteractor()
    stubUnreadableRequest()
    _ = await thrownError { _ = try await interactor.loadRequestData(request: self.request) }

    // When
    await interactor.cancelRequest(request: request)

    // Then
    verifyRecorded(reason: WalletCoreError.unableToPresentAndShare.localizedDescription)
    verify(request).cancel()
  }

  func testCancelRequest_WhenTheRequestWasDeclined_ThenOnlyClosesTheSheet() async {
    // Given
    let interactor = makeInteractor(documents: [Constants.requestedPid(id: "pid")], isOffering: false)
    _ = await thrownError { _ = try await interactor.loadRequestData(request: self.request) }

    // When
    await interactor.cancelRequest(request: request)

    // Then
    verifyRecorded(reason: WalletCoreError.documentOfferingDisabled.localizedDescription)
    verify(request).cancel()
  }

  func testAcceptVerification_WhenTheSystemTakesTheResponse_ThenTheSelectionIsSentAndRecordedAsCompleted() async throws {
    // Given
    let selection = DocumentProviderSelection(documents: [Constants.requestedPid(id: "pid")])
    let interactor = makeInteractor()

    // When
    try await interactor.acceptVerification(request: request, selection: selection)

    // Then
    verify(request).sendResponse(with: equal(to: selection))
    verifyRecorded(reason: nil)
  }

  func testAcceptVerification_WhenTheDocumentWasRevokedMeanwhile_ThenSendsNothingAndRecordsWhy() async {
    // Given
    let selection = DocumentProviderSelection(documents: [Constants.requestedPid(id: "pid")])
    let interactor = makeInteractor(revoked: ["pid": .revoked])

    // When
    let error = await thrownError {
      try await interactor.acceptVerification(request: self.request, selection: selection)
    }

    // Then
    XCTAssertEqual(error as? WalletCoreError, .documentBlocked)
    verify(request, never()).sendResponse(with: any())
    verifyRecorded(reason: WalletCoreError.documentBlocked.localizedDescription)
  }

  func testAcceptVerification_WhenTheUserTurnedTheOfferingOffMeanwhile_ThenSendsNothing() async {
    // Given
    let selection = DocumentProviderSelection(documents: [Constants.requestedPid(id: "pid")])
    let interactor = makeInteractor(isOffering: false)

    // When
    let error = await thrownError {
      try await interactor.acceptVerification(request: self.request, selection: selection)
    }

    // Then
    XCTAssertEqual(error as? WalletCoreError, .documentOfferingDisabled)
    verify(request, never()).sendResponse(with: any())
  }

  func testAcceptVerification_WhenTheRevocationRecordsCannotBeRead_ThenSendsNothingAndRecordsWhy() async {
    // Given
    let selection = DocumentProviderSelection(documents: [Constants.requestedPid(id: "pid")])
    let interactor = makeInteractor()
    stub(walletKitController) { mock in
      when(mock.fetchRevokedDocumentStatuses()).thenThrow(WalletCoreError.unableFetchDocuments)
    }

    // When
    let error = await thrownError {
      try await interactor.acceptVerification(request: self.request, selection: selection)
    }

    // Then
    XCTAssertEqual(error as? WalletCoreError, .unableFetchDocuments)
    verify(request, never()).sendResponse(with: any())
    verifyRecorded(reason: WalletCoreError.unableFetchDocuments.localizedDescription)
  }

  func testAcceptVerification_WhenTheResponseIsNotTaken_ThenRecordsWhyAndNotACompletion() async {
    // Given
    let selection = DocumentProviderSelection(documents: [Constants.requestedPid(id: "pid")])
    let interactor = makeInteractor()
    stub(request) { mock in
      when(mock.sendResponse(with: any())).thenThrow(WalletCoreError.unableToPresentAndShare)
    }

    // When
    let error = await thrownError {
      try await interactor.acceptVerification(request: self.request, selection: selection)
    }

    // Then
    XCTAssertEqual(error as? WalletCoreError, .unableToPresentAndShare)
    verifyRecorded(reason: WalletCoreError.unableToPresentAndShare.localizedDescription)
  }

  func testCancelRequest_WhenTheResponseWasSent_ThenTheRecordedCompletionStays() async throws {
    // Given
    let selection = DocumentProviderSelection(documents: [Constants.requestedPid(id: "pid")])
    let interactor = makeInteractor()
    try await interactor.acceptVerification(request: request, selection: selection)

    // When
    await interactor.cancelRequest(request: request)

    // Then
    verifyRecorded(reason: nil)
    verify(request).cancel()
  }

  func testCancelRequest_WhenTheUserClosesTheSheetTwice_ThenRecordsItOnce() async throws {
    // Given
    let interactor = makeInteractor(documents: [Constants.requestedPid(id: "pid")])
    _ = try await interactor.loadRequestData(request: request)

    // When
    await interactor.cancelRequest(request: request)
    await interactor.cancelRequest(request: request)

    // Then
    verifyRecorded(reason: "Cancelled by the user")
    verify(request, times(2)).cancel()
  }

  func testCancelRequest_WhenAnotherRequestFollowsADeclinedOne_ThenItsOwnOutcomeIsRecorded() async throws {
    // Given
    let interactor = makeInteractor(documents: [Constants.requestedPid(id: "pid")], isOffering: false)
    _ = await thrownError { _ = try await interactor.loadRequestData(request: self.request) }
    stubOffering(true)
    _ = try await interactor.loadRequestData(request: request)

    // When
    await interactor.cancelRequest(request: request)

    // Then
    verify(request, times(2)).completeTransaction(reasonOfNoncompletion: any())
    verify(request, times(1)).completeTransaction(reasonOfNoncompletion: equal(to: "Cancelled by the user"))
  }
}

private extension TestRequestAuthorizationInteractor {

  /// An interactor whose wallet holds `documents` for the request and has the `revoked` records.
  func makeInteractor(
    documents: [DocClaimsModel] = [],
    websiteOrigin: String? = "https://verifier.example",
    revoked: [String: DocumentRevocationStatus] = [:],
    isOffering: Bool = true
  ) -> RequestAuthorizationInteractor {
    stub(request) { mock in
      when(mock.websiteOrigin.get).thenReturn(websiteOrigin)
      when(mock.validate()).thenReturn(DocumentProviderMatch(documents: documents, authorityKeyIdentifier: [1, 2]))
      when(mock.sendResponse(with: any())).thenDoNothing()
      when(mock.completeTransaction(reasonOfNoncompletion: any())).thenDoNothing()
      when(mock.cancel()).thenDoNothing()
    }
    stub(walletKitController) { mock in
      when(mock.fetchRevokedDocumentStatuses()).thenReturn(revoked)
      when(mock.issuerLogoOrigins()).thenReturn(IssuerLogoOrigins(logoOriginsByIssuer: [:]))
    }
    stub(configUiLogic) { mock in
      when(mock.userImageClaimKeys.get).thenReturn(["portrait", "picture"])
    }
    stubOffering(isOffering)
    return RequestAuthorizationInteractorImpl(
      walletKitController: walletKitController,
      configUiLogic: configUiLogic,
      prefsController: prefsController
    )
  }

  func stubUnreadableRequest() {
    stub(request) { mock in
      when(mock.validate()).thenThrow(WalletCoreError.unableToPresentAndShare)
    }
  }

  func stubOffering(_ isOffering: Bool) {
    stub(prefsController) { mock in
      when(mock.getBool(forKey: Prefs.Key.offerDocumentsToApps)).thenReturn(isOffering)
    }
  }

  /// The name of the claim that `item` shows.
  func title(of item: GenericExpandableItem) -> String? {
    guard case .single(let row) = item else { return nil }
    return row.collapsed.overlineText?.toString
  }

  /// Checks that the history entry was ended once, with `reason`; nil records it as completed.
  func verifyRecorded(reason: String?) {
    verify(request, times(1)).completeTransaction(reasonOfNoncompletion: any())
    verify(request, times(1)).completeTransaction(reasonOfNoncompletion: equal(to: reason))
  }

  func thrownError(by action: () async throws -> Void) async -> Error? {
    do {
      try await action()
      return nil
    } catch {
      return error
    }
  }
}
