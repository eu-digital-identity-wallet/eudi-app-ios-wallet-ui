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

@testable import logic_core
@testable import logic_test
@testable import feature_test
@testable import feature_common
@testable import feature_issuance
import OpenID4VCI
import EudiWalletKit

final class TestDocumentOfferInteractor: EudiTest {
  
  var interactor: DocumentOfferInteractor!
  var walletKitController: MockWalletKitController!
  var configLogic: MockConfigLogic!
  var sessionController: MockSessionController!
  
  override func setUp() {
    super.setUp()
    self.walletKitController = MockWalletKitController()
    stub(walletKitController) { mock in
      when(mock.issuerLogoOrigins()).thenReturn(IssuerLogoOrigins(logoOriginsByIssuer: [:]))
    }
    self.configLogic = MockConfigLogic()
    stub(walletKitController) { mock in
      // The offer carries the issuer's registration; tests that need a different scenario
      // override this.
      when(mock.getIssuerRegistration(for: any())).thenReturn(
        .verified(
          details: RegistrationDetails(
            tradeName: "issuer",
            uniqueId: "issuer",
            logoUrl: nil,
            intendedUse: nil,
            privacyPolicyUrl: nil,
            serviceDescription: nil
          )
        )
      )
    }

    self.sessionController = MockSessionController()
    stub(sessionController) { mock in
      when(mock.beginExternalFlow()).thenReturn(0)
      when(mock.endExternalFlow(startedIn: any())).thenDoNothing()
    }
    self.interactor = DocumentOfferInteractorImpl(
      walletController: walletKitController,
      configLogic: configLogic,
      sessionController: sessionController
    )
    stubConfigLogic()
  }
  
  override func tearDown() {
    self.sessionController = nil
    self.interactor = nil
    self.walletKitController = nil
    self.configLogic = nil
  }
  
  func testResumeDynamicIssuance_WhenNoPendingData_ThenReturnNoPending() async {
    // Given
    let config = IssuanceCodeUiConfig(
      offerUri: "",
      issuerName: "Issuer Name",
      txCodeLength: 6,
      docOffers: [],
      successNavigation: .popTo(
        .featureIssuanceModule(
          .credentialOfferRequest(config: NoConfig())
        )
      ),
      navigationCancelType: .pop
    )
    
    stub(walletKitController) { mock in
      when(mock.getDynamicIssuancePendingData()).thenReturn(nil)
    }
    
    // When
    let result = await interactor.resumeDynamicIssuance(
      issuerName: config.issuerName,
      successNavigation: config.successNavigation
    )
    
    // Then
    switch result {
    case .noPending:
      XCTAssert(true)
    default:
      XCTFail("Expected noPending, but got \(result)")
    }
  }
  
  func testResumeDynamicIssuance_WhenDocumentIssued_ThenReturnFailure() async {
    // Given
    let exceptedError = WalletCoreError.unableToIssueAndStore
    
    let config = IssuanceCodeUiConfig(
      offerUri: "",
      issuerName: "Issuer Name",
      txCodeLength: 6,
      docOffers: [],
      successNavigation: .popTo(
        .featureIssuanceModule(
          .credentialOfferRequest(config: NoConfig())
        )
      ),
      navigationCancelType: .pop
    )
    
    let url = URL(filePath: "someURL")!
    
    let document = Document(
      id: "doc-id",
      docType: "type",
      docDataFormat: .sdjwt,
      data: Data(),
      docKeyInfo: nil,
      createdAt: Date(),
      metadata: nil,
      displayName: "My Document",
      status: .issued
    )
    
    let mockPendingData = DynamicIssuancePendingData(
      pendingDoc: document,
      url: url
    )
    
    stub(walletKitController) { mock in
      when(mock.getDynamicIssuancePendingData()).thenReturn(mockPendingData)
      
      when(mock.resumePendingIssuance(
        pendingDoc: any(),
        webUrl: any()
      ))
      .thenThrow(exceptedError)
      
      when(mock.fetchDocuments(with: any())).thenReturn([])
    }
    
    // When
    let result = await interactor.resumeDynamicIssuance(
      issuerName: config.issuerName,
      successNavigation: config.successNavigation
    )
    
    // Then
    switch result {
    case .failure(let error):
      XCTAssertEqual(error.localizedDescription, exceptedError.localizedDescription)
    default:
      XCTFail("Expected success, but got \(result)")
    }
  }
  
  func testResumeDynamicIssuance_WhenDocumentIssued_ThenReturnSuccess() async {
    // Given
    let config = IssuanceCodeUiConfig(
      offerUri: "",
      issuerName: "Issuer Name",
      txCodeLength: 6,
      docOffers: [],
      successNavigation: .popTo(
        .featureIssuanceModule(
          .credentialOfferRequest(config: NoConfig())
        )
      ),
      navigationCancelType: .pop
    )
    
    let url = URL(filePath: "someURL")!
    
    let document = Document(
      id: "doc-id",
      docType: "type",
      docDataFormat: .sdjwt,
      data: Data(),
      docKeyInfo: nil,
      createdAt: Date(),
      metadata: nil,
      displayName: "My Document",
      status: .issued
    )
    
    let mockPendingData = DynamicIssuancePendingData(
      pendingDoc: document,
      url: url
    )
    
    stub(walletKitController) { mock in
      when(mock.getDynamicIssuancePendingData()).thenReturn(mockPendingData)
      
      when(mock.resumePendingIssuance(
        pendingDoc: any(),
        webUrl: any()
      ))
      .thenReturn(document)
      
      when(mock.fetchDocuments(with: any())).thenReturn([Constants.createEuPidModel()])
    }
    
    // When
    let result = await interactor.resumeDynamicIssuance(
      issuerName: config.issuerName,
      successNavigation: config.successNavigation
    )
    
    // Then
    switch result {
    case .success(let documents):
      XCTAssertNotNil(documents)
    default:
      XCTFail("Expected success, but got \(result)")
    }
  }
  
  func testResumeDynamicIssuance_WhenDocumentDeffered_ThenReturnSuccess() async {
    // Given
    let config = IssuanceCodeUiConfig(
      offerUri: "",
      issuerName: "Issuer Name",
      txCodeLength: 6,
      docOffers: [],
      successNavigation: .popTo(
        .featureIssuanceModule(
          .credentialOfferRequest(config: NoConfig())
        )
      ),
      navigationCancelType: .pop
    )
    
    let url = URL(filePath: "someURL")!
    
    let document = Document(
      id: "doc-id",
      docType: "type",
      docDataFormat: .sdjwt,
      data: Data(),
      docKeyInfo: nil,
      createdAt: Date(),
      metadata: nil,
      displayName: "My Document",
      status: .deferred
    )
    
    let mockPendingData = DynamicIssuancePendingData(
      pendingDoc: document,
      url: url
    )
    
    stub(walletKitController) { mock in
      when(mock.getDynamicIssuancePendingData()).thenReturn(mockPendingData)
      
      when(mock.resumePendingIssuance(
        pendingDoc: any(),
        webUrl: any()
      ))
      .thenReturn(document)
      
      when(mock.fetchDocuments(with: any())).thenReturn([Constants.createEuPidModel()])
    }
    
    // When
    let result = await interactor.resumeDynamicIssuance(
      issuerName: config.issuerName,
      successNavigation: config.successNavigation
    )
    
    // Then
    switch result {
    case .success(let route):
      XCTAssertNotNil(route)
    default:
      XCTFail("Expected success, but got \(result)")
    }
  }
  
  func testResumeDynamicIssuance_WhenDocumentPending_ThenReturnFailure() async {
    // Given
    let config = IssuanceCodeUiConfig(
      offerUri: "",
      issuerName: "Issuer Name",
      txCodeLength: 6,
      docOffers: [],
      successNavigation: .popTo(
        .featureIssuanceModule(
          .credentialOfferRequest(config: NoConfig())
        )
      ),
      navigationCancelType: .pop
    )
    
    let url = URL(filePath: "someURL")!
    
    let document = Document(
      id: "doc-id",
      docType: "type",
      docDataFormat: .sdjwt,
      data: Data(),
      docKeyInfo: nil,
      createdAt: Date(),
      metadata: nil,
      displayName: "My Document",
      status: .pending
    )
    
    let mockPendingData = DynamicIssuancePendingData(
      pendingDoc: document,
      url: url
    )
    
    stub(walletKitController) { mock in
      when(mock.getDynamicIssuancePendingData()).thenReturn(mockPendingData)
      
      when(mock.resumePendingIssuance(
        pendingDoc: any(),
        webUrl: any()
      ))
      .thenReturn(document)
      
      when(mock.fetchDocuments(with: any())).thenReturn([Constants.createEuPidModel()])
    }
    
    // When
    let result = await interactor.resumeDynamicIssuance(
      issuerName: config.issuerName,
      successNavigation: config.successNavigation
    )
    
    // Then
    switch result {
    case .failure(let error):
      XCTAssertEqual(error as! WalletCoreError, WalletCoreError.unableToIssueAndStore)
    default:
      XCTFail("Expected success, but got \(result)")
    }
  }
  
  func testIssueDocuments_WhenCancelledDuringPresentationStart_ThenClearsAndStopsSession() async throws {
    // Given
    let interactor = try XCTUnwrap(interactor)
    let presentation = RecordingDynamicIssuanceSession(walletController: walletKitController)
    let pending = Constants.dynamicIssuancePendingDocument
    XCTAssertNotNil(pending.authorizePresentationUrl)
    stub(walletKitController) { mock in
      when(mock.issueDocumentsByOfferUrl(offerUri: any(), docTypes: any(), txCodeValue: any()))
        .thenReturn(IssuanceResult(documents: [pending], issuerRegistration: nil))
      when(mock.startSameDevicePresentation(deepLink: any())).then { _ in
        withUnsafeCurrentTask { $0?.cancel() }
        return presentation.coordinator
      }
    }

    // When
    let result = await Task {
      await interactor.issueDocuments(
        with: "offer",
        issuerName: "Issuer",
        docOffers: [],
        successNavigation: .push(.featureDashboardModule(.dashboard)),
        txCodeValue: nil
      )
    }.value

    // Then
    guard case .cancelled = result else {
      return XCTFail("Expected cancelled issuance")
    }
    presentation.assertClearedAndStopped()
  }

  func testIssueDocuments_WhenTaskIsAlreadyCancelled_ThenSkipsWalletKit() async throws {
    // Given
    let interactor = try XCTUnwrap(interactor)
    stub(walletKitController) { mock in
      when(mock.issueDocumentsByOfferUrl(offerUri: any(), docTypes: any(), txCodeValue: any()))
        .thenThrow(CancellationError())
    }

    // When
    let result = await Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return await interactor.issueDocuments(
        with: "offer",
        issuerName: "Issuer",
        docOffers: [],
        successNavigation: .push(.featureDashboardModule(.dashboard)),
        txCodeValue: nil
      )
    }.value

    // Then
    guard case .cancelled = result else {
      return XCTFail("Expected cancelled issuance")
    }
    verify(walletKitController, never()).issueDocumentsByOfferUrl(offerUri: any(), docTypes: any(), txCodeValue: any())
    verify(sessionController).endExternalFlow(startedIn: any())
  }

  func testIssueDocuments_WhenWalletKitCancels_ThenReturnsCancelled() async {
    // Given
    stub(walletKitController) { mock in
      when(mock.issueDocumentsByOfferUrl(offerUri: any(), docTypes: any(), txCodeValue: any()))
        .thenThrow(CancellationError())
    }

    // When
    let result = await interactor.issueDocuments(
      with: "offer",
      issuerName: "Issuer",
      docOffers: [],
      successNavigation: .push(.featureDashboardModule(.dashboard)),
      txCodeValue: nil
    )

    // Then
    guard case .cancelled = result else {
      return XCTFail("Expected cancelled issuance")
    }
    verify(sessionController).endExternalFlow(startedIn: any())
  }

  func testIssueDocuments_WhenWalletThrowsTrustError_ThenReturnsIssuerNotTrusted() async {
    // Given
    let config = UIConfig.TwoWayNavigationType.push(
      .featureCommonModule(
        .genericSuccess(config: UIConfig.Success(
          title: .init(value: .addDocumentTitle),
          subtitle: .addDocumentTitle,
          buttons: [],
          visualKind: UIConfig.Success.VisualKind.defaultIcon)
        )
      )
    )

    let uri = "uri"
    let txCodeValue = "txCodeValue"

    stub(walletKitController) { mock in
      mock.issueDocumentsByOfferUrl(
        offerUri: uri,
        docTypes: any(),
        txCodeValue: txCodeValue
      )
      .thenThrow(WalletError(description: "issuer not trusted", code: .trustError))
    }

    // When
    let result = await interactor.issueDocuments(
      with: uri,
      issuerName: "issuerName",
      docOffers: [],
      successNavigation: config,
      txCodeValue: txCodeValue
    )

    // Then
    switch result {
    case .issuerNotTrusted:
      XCTAssertTrue(true)
    default:
      XCTFail("Expected .issuerNotTrusted but got \(result)")
    }

    verify(sessionController).beginExternalFlow()
    verify(sessionController).endExternalFlow(startedIn: any())
  }

  func testResumeDynamicIssuance_WhenWalletThrowsTrustError_ThenReturnsIssuerNotTrusted() async {
    // Given
    let config = IssuanceCodeUiConfig(
      offerUri: "",
      issuerName: "Issuer Name",
      txCodeLength: 6,
      docOffers: [],
      successNavigation: .popTo(
        .featureIssuanceModule(
          .credentialOfferRequest(config: NoConfig())
        )
      ),
      navigationCancelType: .pop
    )

    let document = Document(
      id: "doc-id",
      docType: "type",
      docDataFormat: .sdjwt,
      data: Data(),
      docKeyInfo: nil,
      createdAt: Date(),
      metadata: nil,
      displayName: "My Document",
      status: .issued
    )

    let mockPendingData = DynamicIssuancePendingData(
      pendingDoc: document,
      url: URL(filePath: "someURL")!
    )

    stub(walletKitController) { mock in
      when(mock.getDynamicIssuancePendingData()).thenReturn(mockPendingData)

      when(mock.resumePendingIssuance(
        pendingDoc: any(),
        webUrl: any()
      ))
      .thenThrow(WalletError(description: "issuer not trusted", code: .trustError))
    }

    // When
    let result = await interactor.resumeDynamicIssuance(
      issuerName: config.issuerName,
      successNavigation: config.successNavigation
    )

    // Then
    switch result {
    case .issuerNotTrusted:
      XCTAssertTrue(true)
    default:
      XCTFail("Expected .issuerNotTrusted but got \(result)")
    }
  }

  func testIssueDocuments_WhenIssueDocumentsByOfferUrl_ThenReturnFailure() async {
    // Given
    let config = UIConfig.TwoWayNavigationType.push(
      .featureCommonModule(
        .genericSuccess(config: UIConfig.Success(
          title: .init(value: .addDocumentTitle),
          subtitle: .addDocumentTitle,
          buttons: [],
          visualKind: UIConfig.Success.VisualKind.defaultIcon)
        )
      )
    )
    
    let expectedError = WalletCoreError.unableToIssueAndStore
    
    let uri = "uri"
    let txCodeValue = "txCodeValue"
    
    stub(walletKitController) { mock in
      mock.issueDocumentsByOfferUrl(
        offerUri: uri,
        docTypes: any(),
        txCodeValue: txCodeValue
      )
      .thenThrow(expectedError)
    }
    
    // When
    let result = await interactor.issueDocuments(
      with: uri,
      issuerName: "issuerName",
      docOffers: [],
      successNavigation: config,
      txCodeValue: txCodeValue
    )
    
    // Then
    switch result {
    case .failure(let error):
      XCTAssertEqual(error as! WalletCoreError, WalletCoreError.unableToIssueAndStore)
    default:
      XCTFail("Expected success, but got \(result)")
    }
  }
  
  func testIssueDocuments_WhenIssueDocumentsByOfferUrlEmptyDocuments_ThenReturnFailure() async {
    // Given
    let config = UIConfig.TwoWayNavigationType.push(
      .featureCommonModule(
        .genericSuccess(config: UIConfig.Success(
          title: .init(value: .addDocumentTitle),
          subtitle: .addDocumentTitle,
          buttons: [],
          visualKind: UIConfig.Success.VisualKind.defaultIcon)
        )
      )
    )
    
    let uri = "uri"
    let txCodeValue = "txCodeValue"
    
    stub(walletKitController) { mock in
      mock.issueDocumentsByOfferUrl(
        offerUri: uri,
        docTypes: any(),
        txCodeValue: txCodeValue
      )
      .thenReturn(IssuanceResult(documents: [], issuerRegistration: nil))
    }
    
    // When
    let result = await interactor.issueDocuments(
      with: uri,
      issuerName: "issuerName",
      docOffers: [],
      successNavigation: config,
      txCodeValue: txCodeValue
    )
    
    // Then
    switch result {
    case .failure(let error):
      XCTAssertEqual(error as! WalletCoreError, WalletCoreError.unableToIssueAndStore)
    default:
      XCTFail("Expected success, but got \(result)")
    }
  }
  
  func testIssueDocuments_WhenIssueDocumentsByOfferUrl_ThenReturnSuccess() async {
    // Given
    let document = Document(
      id: "doc-id",
      docType: "type",
      docDataFormat: .sdjwt,
      data: Data(),
      docKeyInfo: nil,
      createdAt: Date(),
      metadata: nil,
      displayName: "My Document",
      status: .deferred
    )
    
    let config = UIConfig.TwoWayNavigationType.push(
      .featureCommonModule(
        .genericSuccess(config: UIConfig.Success(
          title: .init(value: .addDocumentTitle),
          subtitle: .addDocumentTitle,
          buttons: [],
          visualKind: UIConfig.Success.VisualKind.defaultIcon)
        )
      )
    )
    
    let uri = "uri"
    let txCodeValue = "txCodeValue"
    
    stub(walletKitController) { mock in
      mock.issueDocumentsByOfferUrl(
        offerUri: uri,
        docTypes: any(),
        txCodeValue: txCodeValue
      )
      .thenReturn(IssuanceResult(documents: [document], issuerRegistration: nil))
    }
    
    // When
    let result = await interactor.issueDocuments(
      with: uri,
      issuerName: "issuerName",
      docOffers: [],
      successNavigation: config,
      txCodeValue: txCodeValue
    )
    
    // Then
    switch result {
    case .deferredSuccess(let route):
      XCTAssertNotNil(route)
    default:
      XCTFail("Expected success, but got \(result)")
    }
  }
  
  func testIssueDocuments_WhenIssueDocumentsByOfferUrlauthorizePresentationUrl_ThenReturnSuccess() async {
    // Given
    let document = Document(
      id: "doc-id",
      docType: "type",
      docDataFormat: .sdjwt,
      data: Data(),
      docKeyInfo: nil,
      createdAt: Date(),
      metadata: nil,
      displayName: "My Document",
      status: .issued
    )
    
    let config = UIConfig.TwoWayNavigationType.push(
      .featureCommonModule(
        .genericSuccess(config: UIConfig.Success(
          title: .init(value: .addDocumentTitle),
          subtitle: .addDocumentTitle,
          buttons: [],
          visualKind: UIConfig.Success.VisualKind.defaultIcon)
        )
      )
    )
    
    let uri = "uri"
    let txCodeValue = "txCodeValue"
    
    stub(walletKitController) { mock in
      mock.issueDocumentsByOfferUrl(
        offerUri: uri,
        docTypes: any(),
        txCodeValue: txCodeValue
      )
      .thenReturn(IssuanceResult(documents: [document], issuerRegistration: nil))
      
      when(mock.fetchDocuments(with: any())).thenReturn([Constants.createEuPidModel()])
    }
    
    // When
    let result = await interactor.issueDocuments(
      with: uri,
      issuerName: "issuerName",
      docOffers: [],
      successNavigation: config,
      txCodeValue: txCodeValue
    )
    
    // Then
    switch result {
    case .partialSuccess(let route):
      XCTAssertNotNil(route)
    default:
      XCTFail("Expected success, but got \(result)")
    }
  }
  
  func testIssueDocuments_WhenIssueDocumentsByOfferUrlWithDocOffers_ThenReturnSuccess() async {
    // Given
    let document = Document(
      id: "doc-id",
      docType: "type",
      docDataFormat: .sdjwt,
      data: Data(),
      docKeyInfo: nil,
      createdAt: Date(),
      metadata: nil,
      displayName: "My Document",
      status: .issued
    )
    
    let docOffers = [
      OfferedDocModel(
        credentialConfigurationIdentifier: "id",
        scope: "scope",
        identifier: "identifier",
        displayName: "My Document",
        algValuesSupported: [],
        claims: [],
        credentialOptions: .init(
          credentialPolicy: .oneTimeUse,
          batchSize: 1
        ),
        keyOptions: nil
      )
    ]
    
    let config = UIConfig.TwoWayNavigationType.push(
      .featureCommonModule(
        .genericSuccess(config: UIConfig.Success(
          title: .init(value: .addDocumentTitle),
          subtitle: .addDocumentTitle,
          buttons: [],
          visualKind: UIConfig.Success.VisualKind.defaultIcon)
        )
      )
    )
    
    let uri = "uri"
    let txCodeValue = "txCodeValue"
    
    stub(walletKitController) { mock in
      mock.issueDocumentsByOfferUrl(
        offerUri: uri,
        docTypes: docOffers,
        txCodeValue: txCodeValue
      )
      .thenReturn(IssuanceResult(documents: [document], issuerRegistration: nil))
      
      when(mock.fetchDocuments(with: any())).thenReturn([Constants.createEuPidModel()])
    }
    
    // When
    let result = await interactor.issueDocuments(
      with: uri,
      issuerName: "issuerName",
      docOffers: docOffers,
      successNavigation: config,
      txCodeValue: txCodeValue
    )
    
    // Then
    switch result {
    case .success(let route):
      XCTAssertNotNil(route)
    default:
      XCTFail("Expected success, but got \(result)")
    }
  }
  
  func testProcessOfferRequest_WhenResolveOfferUrlDocTypes_ThenReturnFailure() async {
    // Given
    let uri = "uri"
    let exceptedError = WalletCoreError.unableToIssueAndStore
    
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenThrow(exceptedError)
      
      mock.fetchIssuedDocuments(with: any()).thenReturn([Constants.createEuPidModel()])
    }
    
    // When
    let result = await interactor.processOfferRequest(with: uri)
    
    // Then
    switch result {
    case .failure(let error):
      XCTAssertEqual(error as! WalletCoreError, WalletCoreError.unableToIssueAndStore)
    default:
      XCTFail("Expected success, but got \(result)")
    }
  }
  
  func testOfferedIssuance_WhenModelTransforms_ThenToDocumentOfferUIModel() {
    // Given
    let docModel = OfferedDocModel(
      credentialConfigurationIdentifier: "id",
      docType: "type",
      scope: "scope",
      identifier: "identifier",
      displayName: "Display Name",
      algValuesSupported: [],
      claims: [],
      credentialOptions: .init(
        credentialPolicy: .oneTimeUse,
        batchSize: 1
      ),
      keyOptions: nil
    )
    
    let issuanceModel = OfferedIssuanceModel(
      issuerName: "Issuer",
      issuerLogoUrl: "https://logo.com/logo.png",
      docModels: [docModel],
      txCodeSpec: TxCode(inputMode: .text, length: 6, description: "description")
    )
    
    // When
    let offerUI = issuanceModel.transformToDocumentOfferUi(allowedLogoOrigins: ["https://logo.com"])
    
    // Then
    XCTAssertEqual(offerUI.issuerName, "Issuer")
    XCTAssertEqual(offerUI.issuerLogo?.absoluteString, "https://logo.com/logo.png")
    XCTAssertNil(issuanceModel.transformToDocumentOfferUi(allowedLogoOrigins: ["https://issuer.example"]).issuerLogo)
    XCTAssertEqual(offerUI.uiOffers.count, 1)
    XCTAssertEqual(offerUI.uiOffers.first?.documentName, "Display Name")
    XCTAssertEqual(offerUI.txCode?.isRequired, true)
    XCTAssertEqual(offerUI.txCode?.codeLenght, 6)
  }
  
  func testDocumentOffer_WhenTheMockUIModelIsCreated_ThenItHoldsThePlaceholderOffers() {
    // When
    let mock = DocumentOfferUIModel.mock()

    // Then
    XCTAssertEqual(mock.issuerName, LocalizableStringKey.unknownIssuer.toString)
    XCTAssertNil(mock.issuerLogo)
    XCTAssertNil(mock.txCode)
    XCTAssertEqual(mock.uiOffers.count, 5)
    XCTAssertEqual(mock.uiOffers.first?.documentName, "Document Name")
    
    for offer in mock.uiOffers {
      XCTAssertEqual(offer.listItem.mainContent.asString, "Document Name")
    }
    XCTAssertEqual(mock.docOffers.count, 0)
  }
  
  func testProcessOfferRequest_WhenTheIssuerMetadataIsNotTrusted_ThenReturnsIssuerNotTrusted() async {
    // Given
    let uri = "uri"
    let error = WalletError(
      description: "Unable to resolve credential offer: Credential issuer metadata is not issued by a trusted issuer",
      code: .offerResolutionFailed,
      innerError: CredentialIssuerMetadataError.invalidIssuerTrust
    )
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenThrow(error)
      mock.fetchIssuedDocuments(with: any()).thenReturn([Constants.createEuPidModel()])
    }

    // When
    let result = await interactor.processOfferRequest(with: uri)

    // Then
    switch result {
    case .issuerNotTrusted:
      XCTAssertTrue(true)
    default:
      XCTFail("Expected .issuerNotTrusted, got \(result)")
    }
  }

  func testProcessOfferRequest_WhenTheIssuerIsUnreachable_ThenReturnsFailure() async {
    // Given
    let uri = "uri"
    let error = WalletError(
      description: "Unable to resolve credential offer",
      code: .offerResolutionFailed,
      innerError: CredentialIssuerMetadataError.unableToFetchCredentialIssuerMetadata(
        cause: URLError(.notConnectedToInternet)
      )
    )
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenThrow(error)
      mock.fetchIssuedDocuments(with: any()).thenReturn([Constants.createEuPidModel()])
    }

    // When
    let result = await interactor.processOfferRequest(with: uri)

    // Then
    switch result {
    case .failure:
      XCTAssertTrue(true)
    default:
      XCTFail("Expected failure, got \(result)")
    }
  }

  /// An offer with txCodeSpec.length outside the 4...6 range hits the
  /// failure branch in processOfferRequest (lines 59-63).
  func testProcessOfferRequest_WhenTxCodeLengthOutOfRange_ThenReturnsTransactionCodeFormatFailure() async {
    // Given
    let uri = "uri"
    let offer = OfferedIssuanceModel(
      issuerName: "issuerName",
      issuerLogoUrl: "https://logo",
      docModels: [],
      txCodeSpec: TxCode(inputMode: .numeric, length: 3, description: "")
    )
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenReturn(offer)
      mock.fetchIssuedDocuments(with: any()).thenReturn([Constants.createEuPidModel()])
    }

    // When
    let result = await interactor.processOfferRequest(with: uri)

    // Then
    switch result {
    case .failure(let error):
      if case .transactionCodeFormat = error as? WalletCoreError {
        XCTAssertTrue(true)
      } else {
        XCTFail("Expected .transactionCodeFormat, got \(error)")
      }
    default:
      XCTFail("Expected failure, got \(result)")
    }
  }

  func testProcessOfferRequest_WhenTxCodeHasNoLength_ThenReturnsTransactionCodeFormatFailure() async {
    // Given
    let uri = "uri"
    let offer = OfferedIssuanceModel(
      issuerName: "issuerName",
      issuerLogoUrl: "https://logo",
      docModels: [],
      txCodeSpec: TxCode(inputMode: .numeric, length: nil, description: "")
    )
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenReturn(offer)
      mock.fetchIssuedDocuments(with: any()).thenReturn([Constants.createEuPidModel()])
    }

    // When
    let result = await interactor.processOfferRequest(with: uri)

    // Then
    guard case .failure(let error) = result, case .transactionCodeFormat = error as? WalletCoreError else {
      return XCTFail("Expected .transactionCodeFormat, got \(result)")
    }
  }

  func testProcessOfferRequest_WhenTxCodeIsLongerThanSix_ThenReturnsTransactionCodeFormatFailure() async {
    // Given
    let uri = "uri"
    let offer = OfferedIssuanceModel(
      issuerName: "issuerName",
      issuerLogoUrl: "https://logo",
      docModels: [],
      txCodeSpec: TxCode(inputMode: .numeric, length: 7, description: "")
    )
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenReturn(offer)
      mock.fetchIssuedDocuments(with: any()).thenReturn([Constants.createEuPidModel()])
    }

    // When
    let result = await interactor.processOfferRequest(with: uri)

    // Then
    guard case .failure(let error) = result, case .transactionCodeFormat = error as? WalletCoreError else {
      return XCTFail("Expected .transactionCodeFormat, got \(result)")
    }
  }

  func testProcessOfferRequest_WhenTxCodeHasSixDigits_ThenIsNotRefusedForTheCode() async {
    // Given
    let uri = "uri"
    let offer = OfferedIssuanceModel(
      issuerName: "issuerName",
      issuerLogoUrl: "https://logo",
      docModels: [],
      txCodeSpec: TxCode(inputMode: .numeric, length: 6, description: "")
    )
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenReturn(offer)
      mock.fetchIssuedDocuments(with: any()).thenReturn([Constants.createEuPidModel()])
      mock.getIssuerRegistration(for: any()).thenReturn(nil)
    }

    // When
    let result = await interactor.processOfferRequest(with: uri)

    // Then
    if case .failure(let error) = result, case .transactionCodeFormat = error as? WalletCoreError {
      XCTFail("A six-digit numeric code must be accepted")
    }
  }

  func testProcessOfferRequest_WhenTxCodeHasAValidLength_ThenIsNotRefusedForTheCode() async {
    // Given
    let uri = "uri"
    let offer = OfferedIssuanceModel(
      issuerName: "issuerName",
      issuerLogoUrl: "https://logo",
      docModels: [],
      txCodeSpec: TxCode(inputMode: .numeric, length: 4, description: "")
    )
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenReturn(offer)
      mock.fetchIssuedDocuments(with: any()).thenReturn([Constants.createEuPidModel()])
      mock.getIssuerRegistration(for: any()).thenReturn(nil)
    }

    // When
    let result = await interactor.processOfferRequest(with: uri)

    // Then
    if case .failure(let error) = result, case .transactionCodeFormat = error as? WalletCoreError {
      XCTFail("A four-digit numeric code must be accepted")
    }
  }

  /// inputMode == .text also trips the txCode guard regardless of length.
  func testProcessOfferRequest_WhenTxCodeInputModeIsText_ThenReturnsTransactionCodeFormatFailure() async {
    // Given
    let uri = "uri"
    let offer = OfferedIssuanceModel(
      issuerName: "issuerName",
      issuerLogoUrl: "https://logo",
      docModels: [],
      txCodeSpec: TxCode(inputMode: .text, length: 5, description: "")
    )
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenReturn(offer)
      mock.fetchIssuedDocuments(with: any()).thenReturn([Constants.createEuPidModel()])
    }

    // When
    let result = await interactor.processOfferRequest(with: uri)

    // Then
    switch result {
    case .failure(let error):
      if case .transactionCodeFormat = error as? WalletCoreError {
        XCTAssertTrue(true)
      } else {
        XCTFail("Expected .transactionCodeFormat, got \(error)")
      }
    default:
      XCTFail("Expected failure, got \(result)")
    }
  }

  /// forcePidActivation is true (default stub), no PID is stored,
  /// and the offer contains no PID document types. Hits the missingPid
  /// failure branch (lines 78-80).
  func testProcessOfferRequest_WhenForcePidActivationButNoPidStoredOrOffered_ThenMissingPidFailure() async {
    // Given
    let uri = "uri"
    let nonPidOffer = OfferedDocModel(
      credentialConfigurationIdentifier: "non-pid-id",
      docType: "non-pid-doctype",
      scope: "scope",
      identifier: "identifier",
      displayName: "Other Doc",
      algValuesSupported: [],
      claims: [],
      credentialOptions: .init(credentialPolicy: .oneTimeUse, batchSize: 1),
      keyOptions: nil
    )
    let offer = OfferedIssuanceModel(
      issuerName: "issuerName",
      issuerLogoUrl: "https://logo",
      docModels: [nonPidOffer],
      txCodeSpec: nil
    )
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenReturn(offer)
      mock.fetchIssuedDocuments(with: any()).thenReturn([])
    }

    // When
    let result = await interactor.processOfferRequest(with: uri)

    // Then
    switch result {
    case .failure(let error):
      XCTAssertEqual(error as? WalletCoreError, WalletCoreError.missingPid)
    default:
      XCTFail("Expected missingPid failure, got \(result)")
    }
  }

  /// The offer resolves, but the issuer never established a registration — the case of an
  /// issuer that publishes no registration certificate at all.
  /// the flow stops before the offer screen is built, rather than issuing and undoing it.
  func testProcessOfferRequest_WhenIssuerRegistrationIsBlocked_ThenReturnRegistrationBlocked() async {
    // Given
    let uri = "uri"
    let offer = OfferedIssuanceModel(
      issuerName: "issuerName",
      issuerLogoUrl: "https://logo",
      docModels: [],
      txCodeSpec: nil
    )
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenReturn(offer)
      mock.fetchIssuedDocuments(with: any()).thenReturn([Constants.createEuPidModel()])
      when(mock.getIssuerRegistration(for: any())).thenReturn(
        .blocked(reason: .notRegisteredAsProvider)
      )
    }

    // When
    let result = await interactor.processOfferRequest(with: uri)

    // Then
    switch result {
    case .registrationBlocked(let reason):
      XCTAssertEqual(reason, .notRegisteredAsProvider)
    default:
      XCTFail("Expected registrationBlocked, got \(result)")
    }
  }

  func testProcessOfferRequest_WhenResolveOfferUrlDocTypes_ThenReturnSuccess() async {
    // Given
    let expectedDocumentOfferUIModel = DocumentOfferUIModel(
      issuerName: "issuerName",
      issuerLogo: URL(string: "issuerLogoUrl"),
      txCode: DocumentOfferUIModel.TxCode(isRequired: true, codeLenght: 6),
      uiOffers: [],
      docOffers: []
    )
    
    let uri = "uri"
    let docModels = [
      OfferedDocModel(
        credentialConfigurationIdentifier: "id",
        scope: "scope",
        identifier: "identifier",
        displayName: "My Document",
        algValuesSupported: [],
        claims: [],
        credentialOptions: .init(
          credentialPolicy: .oneTimeUse,
          batchSize: 1
        ),
        keyOptions: nil
      )
    ]
    
    let offeredIssuanceModel =  OfferedIssuanceModel(
      issuerName: "issuerName",
      issuerLogoUrl: "issuerLogoUrl",
      docModels: docModels,
      txCodeSpec: nil
    )
    
    stub(walletKitController) { mock in
      mock.resolveOfferUrlDocTypes(offerUri: uri).thenReturn(offeredIssuanceModel)
      
      mock.fetchIssuedDocuments(with: any()).thenReturn([Constants.createEuPidModel()])
    }
    
    // When
    let result = await interactor.processOfferRequest(with: uri)
    
    // Then
    switch result {
    case .success(let doc, _):
      XCTAssertEqual(doc.issuerName, expectedDocumentOfferUIModel.issuerName)
    default:
      XCTFail("Expected success, but got \(result)")
    }
  }

  func testIssueDocuments_WhenOneOfTwoOfferedDocumentsIsIssued_ThenTheSuccessScreenNamesTheOther() async {
    // Given
    let document = Document(
      id: "doc-id",
      docType: "type",
      docDataFormat: .sdjwt,
      data: Data(),
      docKeyInfo: nil,
      createdAt: Date(),
      metadata: nil,
      displayName: "My Document",
      status: .issued
    )
    stub(walletKitController) { mock in
      when(mock.issueDocumentsByOfferUrl(offerUri: any(), docTypes: any(), txCodeValue: any()))
        .thenReturn(IssuanceResult(documents: [document], issuerRegistration: nil))
      when(mock.fetchDocuments(with: any())).thenReturn([Constants.createEuPidModel()])
    }

    // When
    let result = await interactor.issueDocuments(
      with: "uri",
      issuerName: "issuerName",
      docOffers: [
        offeredDocument(docType: "type", name: "My Document"),
        offeredDocument(docType: "other", name: "Other Document")
      ],
      successNavigation: .push(.featureDashboardModule(.dashboard)),
      txCodeValue: nil
    )

    // Then
    guard
      case .partialSuccess(let route) = result,
      case .featureIssuanceModule(.issuanceSuccess(let config, _)) = route
    else {
      return XCTFail("Expected a partial success, got \(result)")
    }

    XCTAssertEqual((config as? DocumentSuccessUIConfig)?.notIssuedDocumentNames, ["Other Document"])
  }

  func testNotIssuedDocumentNames_WhenOneOfTwoOfferedDocumentsIsIssued_ThenNamesTheOther() {
    // Given
    let offered = [
      offeredDocument(docType: "eu.europa.ec.eudi.pid.1", name: "PID"),
      offeredDocument(docType: "org.iso.18013.5.1.mDL", name: "Driving Licence")
    ]

    // When
    let names = DocumentOfferInteractorImpl.notIssuedDocumentNames(
      offered: offered,
      issuedDocTypes: ["eu.europa.ec.eudi.pid.1"]
    )

    // Then
    XCTAssertEqual(names, ["Driving Licence"])
  }

  func testNotIssuedDocumentNames_WhenTwoOfTheSameTypeAreOfferedAndOneIsIssued_ThenNamesOne() {
    // Given
    let offered = [
      offeredDocument(docType: "eu.europa.ec.eudi.pid.1", name: "PID"),
      offeredDocument(docType: "eu.europa.ec.eudi.pid.1", name: "PID (second)")
    ]

    // When
    let names = DocumentOfferInteractorImpl.notIssuedDocumentNames(
      offered: offered,
      issuedDocTypes: ["eu.europa.ec.eudi.pid.1"]
    )

    // Then
    XCTAssertEqual(names, ["PID (second)"])
  }

}

private extension TestDocumentOfferInteractor {
  func stubConfigLogic() {
    stub(configLogic) { mock in
      when(mock.forcePidActivation.get).thenReturn(true)
    }
  }
}

private extension TestDocumentOfferInteractor {

  func offeredDocument(docType: String, name: String) -> OfferedDocModel {
    OfferedDocModel(
      credentialConfigurationIdentifier: name,
      docType: docType,
      scope: nil,
      identifier: nil,
      displayName: name,
      algValuesSupported: [],
      claims: [],
      credentialOptions: .init(credentialPolicy: .oneTimeUse, batchSize: 1),
      keyOptions: nil
    )
  }
}
