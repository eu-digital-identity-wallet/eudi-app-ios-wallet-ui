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
import SwiftUI
import logic_storage
import logic_api
import enum OpenID4VCI.CredentialOfferRequest
import struct OpenID4VCI.CredentialOfferRequestObject
import struct OpenID4VCI.Fetcher

private enum KeyIdentifier: String, KeyChainWrapper {
  public var value: String {
    self.rawValue
  }
  case dynamicIssuancePendingUrl
}

public protocol WalletKitController: Sendable {

  var wallet: EudiWallet { get }

  func startProximityPresentation() async -> ProximitySessionCoordinator
  func startSameDevicePresentation(deepLink: URLComponents) async -> RemoteSessionCoordinator
  func startCrossDevicePresentation(urlString: String) async -> RemoteSessionCoordinator
  func stopPresentation() async
  /// Clears `coordinator` as the active remote session if it still is; a session that started after it stays. The
  /// caller stops the coordinator itself.
  func stopRemotePresentation(_ coordinator: RemoteSessionCoordinator) async
  /// Stops the Bluetooth session of `coordinator` only while it is the active one, so a presentation that ends
  /// never stops one that started after it.
  func stopProximityPresentation(_ coordinator: ProximitySessionCoordinator) async

  func fetchAllDocuments() async -> [any DocClaimsDecodable]
  func fetchDeferredDocuments() async -> [WalletStorage.Document]
  func fetchIssuedDocuments() async -> [any DocClaimsDecodable]
  func fetchIssuedDocuments(with types: [DocumentTypeIdentifier]) async -> [any DocClaimsDecodable]
  func fetchMainPidDocument() async -> (any DocClaimsDecodable)?
  func fetchDocument(with id: String) async -> (any DocClaimsDecodable)?
  func fetchDocuments(with ids: [String]) async -> [any DocClaimsDecodable]
  func clearAllDocuments() async throws
  func deleteDocument(with id: String, status: DocumentStatus) async throws
  /// Loads the documents into WalletKit. It leaves the Digital Credential API registrations to the caller's
  /// `reconcileRegistrations()`, so that a slow registration store does not hold up the documents.
  func loadDocuments() async throws
  /// Whether the wallet holds any document, read from the Keychain without loading one: the query asks
  /// for no attributes and no data. A read error throws `KeyChainError.readFailed`.
  func hasStoredDocuments() async throws -> Bool
  func issueDocuments(
    issuerId: String,
    identifiers: [String],
    docTypeIdentifier: DocumentTypeIdentifier
  ) async throws -> IssuanceResult
  /// Throws `WalletCoreError.documentBlocked` for a document the issuer has revoked or suspended, checked just
  /// before the issuer is asked, so a background re-issuance that chose the document earlier refuses it too.
  /// Throws `WalletCoreError.reIssuanceTypeChanged` when the issuer's credential configuration no longer carries
  /// the document's format and type. WalletKit refuses before it asks for the credential, so the document is kept;
  /// its own message names the configuration, so it is replaced here by one the user can read.
  func reIssueDocument(
    identifier: String,
    isBackgroundOperation: Bool
  ) async throws -> WalletStorage.Document
  func getDocumentCredentialOptions(with id: String) async -> CredentialOptions?
  /// Throws `DeferredDocumentDeletedError` when the document is deleted before or while it is requested; the deletion
  /// then removes the document's entry. Before asking, moves the entry's next attempt one wait ahead, so an app closed
  /// before the answer arrives doesn't ask again at once when it opens. Throws `DeferredEntryStorageError` when the
  /// entry can't be read or written; nothing is asked then.
  func requestDeferredIssuance(with doc: WalletStorage.Document) async throws -> any DocClaimsDecodable
  func resolveOfferUrlDocTypes(offerUri: String) async throws -> OfferedIssuanceModel
  func issueDocumentsByOfferUrl(
    offerUri: String,
    docTypes: [OfferedDocModel],
    txCodeValue: String?
  ) async throws -> IssuanceResult
  func parseDocClaim(
    docId: String,
    groupId: String,
    docClaim: DocClaim,
    type: DocumentElementType,
    parser: (String) -> String
  ) async -> [DocumentElementClaim]
  func retrieveLogFileUrl() async -> URL?
  func resumePendingIssuance(pendingDoc: WalletStorage.Document, webUrl: URL?) async throws -> WalletStorage.Document
  func storeDynamicIssuancePendingUrl(with url: URL) async
  func getDynamicIssuancePendingData() async -> DynamicIssuancePendingData?
  func getScopedDocuments() async -> ScopedDocumentsResult
  func getDocumentCategories() async -> DocumentCategories

  func isDocumentBookmarked(with id: String) async -> Bool
  func storeBookmarkedDocument(with id: String) async throws
  func removeBookmarkedDocument(with id: String) async throws

  func fetchTransactionLog(with id: String) async throws -> TransactionLogDomain
  /// The transaction history. An empty store gives an empty result; a failed read throws.
  func fetchTransactionLogs() async throws -> [TransactionLogDomain]
  /// Opens the store of the wallet's own records: the transaction history, the bookmarks, and the revocation, status
  /// refresh, re-issuance and deferred request records. Throws when it cannot be opened.
  func openRecords() async throws
  /// Replaces a store that cannot be opened with an empty one. Nothing else is deleted, and a store that opens after
  /// all keeps its records.
  func replaceUnreadableRecords() async throws
  /// Deletes the wallet's own records for the factory reset: the transaction history first, then the bookmarks,
  /// the revocation records, the re-issuance failures and the status refresh failures; then erases the store, so
  /// no deleted row stays readable on disk. A record that cannot be deleted from a damaged store does not stop the
  /// reset: it goes with the store. Throws when the store cannot be erased.
  func deleteAllRecords() async throws
  /// Changes whenever the transaction history is written or deleted, so a reader can tell whether it changed.
  func fetchTransactionLogRevision() async -> String
  func deleteTransactionLog(with id: String) async throws
  func fetchPresentationActions(parentPresentationId: String) async throws -> [TransactionLogDomain]
  func recordDataDeletionRequest(for presentation: TransactionLogDomain.Presentation, contactUrl: URL) async throws
  func recordDpaReport(for presentation: TransactionLogDomain.Presentation, contactUrl: URL) async throws

  /// The revocation record of every document that has one. A record without a status, or with one this
  /// build does not know, counts as unrecognised. An empty store gives an empty result; a failed read throws.
  func fetchRevokedDocumentStatuses() async throws -> [String: DocumentRevocationStatus]
  /// Stores or replaces the revocation record of each document, and takes the documents out of the Digital
  /// Credential API registrations.
  func storeRevokedDocuments(with statuses: [String: DocumentRevocationStatus]) async throws
  /// Removes the revocation record of each document, and offers the documents through the Digital Credential API
  /// again.
  func removeRevokedDocuments(with ids: [String]) async throws
  /// The revocation record of one document, or `nil` if it has none.
  func getDocumentRevocationStatus(with id: String) async -> DocumentRevocationStatus?

  /// The documents whose status could not be refreshed at the last revocation check. An empty store
  /// gives an empty set; a failed read throws.
  func fetchStatusRefreshFailures() async throws -> Set<String>
  /// Records that the status of each document could not be refreshed.
  func storeStatusRefreshFailures(ids: [String]) async throws
  /// Removes the refresh-failure record of each document, after a check has read its status again.
  func removeStatusRefreshFailures(ids: [String]) async throws
  /// Whether the last revocation check could not refresh the document's status.
  func hasStatusRefreshFailure(with id: String) async -> Bool

  /// `docType` is the document's mdoc docType or SD-JWT vct; WalletKit uses it to pick the ETSI trust context the
  /// status-list token is checked against.
  func getDocumentStatus(for statusList: MdocDataModel18013.StatusList, docType: String) async throws -> CredentialStatus
  func isDocumentLowOnCredentials(document: (any DocClaimsDecodable)?) async -> Bool

  func storeFailedReIssuedDocuments(ids: [String]) async throws
  func removeAllFailedReIssuedDocuments() async throws
  /// Whether the last background re-issuance could not renew the document.
  func hasReIssuanceFailure(with id: String) async -> Bool
  /// Deferred documents whose last request in this run of the app failed and that are still asked again, and those no
  /// longer requested: expired or untrusted, until the user deletes them. A request that is still pending or issued
  /// clears the first; they aren't stored, so a new launch shows them pending until a request fails again. Stored ones
  /// are left out if the entries can't be read.
  func fetchFailedDeferredDocumentIds() async -> Set<String>
  /// Marks the documents the list shows as issued as seen, and returns those whose deferred credential arrived in this
  /// run of the app and that the list hadn't pointed out yet, so it points each out once. Kept here, not in a screen,
  /// so none is lost while the list isn't on screen or is built again after a lock. Not stored: a new launch points
  /// out nothing.
  func markIssuedDeferredDocumentsSeen(_ ids: Set<String>) async -> Set<String>

  func refreshUsageCounters() async throws
  func getIssuerRegistration(for offer: OfferedIssuanceModel) async -> IssuerRegistration?
  /// Registers the documents for the Digital Credential API, or withdraws every registration while the user has
  /// turned the offering off (`Prefs.Key.offerDocumentsToApps`).
  func reconcileRegistrations() async
  /// Where each issuer's logo may load from: its own origin and its `VciConfig.logoOrigins`.
  func issuerLogoOrigins() async -> IssuerLogoOrigins
  /// The issuer's registration for the issuer-list flow and re-issuance, resolved before the issuer is contacted. A
  /// lookup that fails refuses for a trust failure and throws any other error, so a failure never reads as "no
  /// registration"; with the check off nothing is looked up.
  func getIssuerRegistration(issuerId: String, configIds: [String]) async throws -> IssuerRegistration?

  func getVerifierRegistration(
    policy: WrpRegistrationPolicy?,
    trustViolations: [String],
    overaskedClaims: [logic_core.OveraskedClaim],
    verifierName: String?,
    verifierIsTrusted: Bool,
    isNotBoundToRequester: Bool,
    transactionIdentifier: String
  ) async -> RelyingPartyRegistration

  func getVerifierRegistrationForFailedRequest() async -> RelyingPartyRegistration?
}

final actor WalletKitControllerImpl: WalletKitController {

  let wallet: EudiWallet
  private let sessionCoordinatorHolder: SessionCoordinatorHolder

  private let walletKitConfig: WalletKitConfig
  private let configLogic: ConfigLogic
  private let keyChainController: KeyChainController
  private let bookmarkStorageController: any BookmarkStorageController
  private let transactionLogStorageController: any TransactionLogStorageController
  private let revokedDocumentStorageController: any RevokedDocumentStorageController
  private let failedReIssuedDocStorageController: any FailedReIssuedDocStorageController
  private let statusRefreshFailureStorageController: any StatusRefreshFailureStorageController
  private let deferredIssuanceStorageController: any DeferredIssuanceStorageController
  private let storageEraseController: StorageEraseController
  private let documentRegistrationManager: DocumentRegistrationManager
  private let documentStorageService: any DataStorageService
  private let prefsController: PrefsController
  /// Internal so tests can hold a deferred request open.
  let deferredRequestGate = DeferredRequestGate()
  private let registrationCheckProvider: RegistrationCheckProvider
  private let registrationRunner = SerialCheckRunner()
  /// "Check Registration Certificates" as WalletKit was configured with it at launch; the setting applies after a
  /// restart, so the app's own decisions follow the same value.
  private let isRegistrationChecked: Bool
  /// The OpenID4VP configuration built at launch, so every remote presentation applies the registration-check setting
  /// read then, as the app's own decisions do (`isRegistrationChecked`), until the app restarts.
  private let openID4VpConfig: OpenId4VpConfiguration
  /// The issuers WalletKit was configured with at launch, for what every offer and every list of documents asks. Each
  /// reading of the configuration loads its certificates again.
  private let issuersConfig: [String: VciConfig]
  /// The app's HTTP session, the one WalletKit also uses, through which the app fetches an offer passed by reference.
  private let urlSession: URLSession
  /// The link WalletKit got for each offer resolved, by the link the wallet received, so the issuance that follows
  /// uses the offer that was checked, also when another offer was opened in between.
  private var resolvedOfferLinks: [String: String] = [:]
  /// See `markIssuedDeferredDocumentsSeen(_:)`. Leaves with the document when it is deleted.
  private var unseenIssuedDeferredDocumentIds: Set<String> = []
  /// See `fetchFailedDeferredDocumentIds()`. Leaves with the document when it is deleted.
  private var failedDeferredRequestIds: Set<String> = []

  init(
    walletKitConfig: WalletKitConfig,
    configLogic: ConfigLogic,
    keyChainController: KeyChainController,
    sessionCoordinatorHolder: SessionCoordinatorHolder,
    bookmarkStorageController: any BookmarkStorageController,
    transactionLogStorageController: any TransactionLogStorageController,
    revokedDocumentStorageController: any RevokedDocumentStorageController,
    failedReIssuedDocStorageController: any FailedReIssuedDocStorageController,
    statusRefreshFailureStorageController: any StatusRefreshFailureStorageController,
    deferredIssuanceStorageController: any DeferredIssuanceStorageController,
    storageEraseController: StorageEraseController,
    networkSessionProvider: NetworkSessionProvider,
    documentRegistrationManager: DocumentRegistrationManager,
    prefsController: PrefsController,
    registrationCheckProvider: RegistrationCheckProvider
  ) {
    self.walletKitConfig = walletKitConfig
    self.configLogic = configLogic
    self.keyChainController = keyChainController
    self.sessionCoordinatorHolder = sessionCoordinatorHolder
    self.bookmarkStorageController = bookmarkStorageController
    self.transactionLogStorageController = transactionLogStorageController
    self.revokedDocumentStorageController = revokedDocumentStorageController
    self.failedReIssuedDocStorageController = failedReIssuedDocStorageController
    self.statusRefreshFailureStorageController = statusRefreshFailureStorageController
    self.deferredIssuanceStorageController = deferredIssuanceStorageController
    self.storageEraseController = storageEraseController
    self.documentRegistrationManager = documentRegistrationManager
    self.prefsController = prefsController
    self.registrationCheckProvider = registrationCheckProvider
    if walletKitConfig.logFileName == nil {
      Self.removeLogFileOfAnEarlierBuild()
    }
    self.isRegistrationChecked = walletKitConfig.validateIssuerRegistrationCertificate
    let openID4VpConfig = walletKitConfig.vpConfig
    self.openID4VpConfig = openID4VpConfig
    let issuersConfig = walletKitConfig.issuersConfig
    self.issuersConfig = issuersConfig
    self.urlSession = networkSessionProvider.urlSession

    let documentStorageService = KeyChainStorageService(
      serviceName: configLogic.keyChainConfig.documentStorageServiceName,
      accessGroup: configLogic.keyChainConfig.keychainAccessGroup
    )
    self.documentStorageService = documentStorageService

    do {
      wallet = try EudiWallet(
        eudiWalletConfig: EudiWalletConfiguration(
          serviceName: configLogic.keyChainConfig.documentStorageServiceName,
          accessGroup: configLogic.keyChainConfig.keychainAccessGroup,
          userAuthenticationRequired: walletKitConfig.userAuthenticationRequired,
          deviceAuthMethod: .deviceSignature,
          uiCulture: Locale.current.systemLanguageCode,
          logFileName: walletKitConfig.logFileName
        ),
        trustConfig: walletKitConfig.trustConfiguration,
        storageService: documentStorageService,
        openID4VpConfig: openID4VpConfig,
        openID4VciConfigurations: issuersConfig.mapValues { $0.config },
        networking: networkSessionProvider.urlSession,
        transactionLogger: walletKitConfig.transactionLogger,
        trustMarkSource: walletKitConfig.trustMarkSource
      )
    } catch {
      fatalError("Unable to Initialize WalletKit: \(error)")
    }
  }

  /// Resolves the offer behind `offerUri` only if the offer itself names a configured issuer as its
  /// `credential_issuer` (`checkedOfferLink(for:)`), and keeps the link WalletKit got for the issuance that follows.
  func resolveOfferUrlDocTypes(offerUri: String) async throws -> OfferedIssuanceModel {
    let offerLink = try await checkedOfferLink(for: offerUri)
    resolvedOfferLinks[offerUri] = offerLink
    return try await wallet.resolveOfferUrlDocTypes(
      offerUri: offerLink,
      authFlowRedirectionURI: nil
    )
  }

  /// The link WalletKit gets for the offer behind `offerUri`, refused (`WalletCoreError.issuerNotConfigured`) unless
  /// the offer names one of the configured issuers as its own `credential_issuer`, compared exactly, which is the
  /// issuer WalletKit then contacts. An offer passed by value is checked as it is. One passed by reference is fetched
  /// here, through the app's session, from an address on a configured issuer's origin (`OfferIssuer`; redirects are
  /// followed), and checked before WalletKit sees it; WalletKit then gets it by value, so it does not fetch the offer
  /// again. An offer that cannot be fetched or read fails as WalletKit fails it (`offerFetchError(for:)`).
  private func checkedOfferLink(for offerUri: String) async throws -> String {
    try requireConfiguredIssuer(of: offerUri)
    guard case .fetchByReference(let reference) = try CredentialOfferRequest(urlString: offerUri) else {
      return offerUri
    }
    let offer: String
    do {
      offer = try await Fetcher<CredentialOfferRequestObject>(session: urlSession).fetchString(url: reference).get()
    } catch {
      throw Self.offerFetchError(for: error)
    }
    guard let offerLink = OfferIssuer.byValueLink(offerUri: offerUri, offer: offer) else {
      throw Self.offerFetchError()
    }
    switch OfferIssuer.of(offerUri: offerLink, configuredIssuers: configuredIssuers) {
    case .configured:
      return offerLink
    case .notConfigured:
      throw WalletCoreError.issuerNotConfigured
    case .unreadable:
      throw Self.offerFetchError()
    }
  }

  /// The error WalletKit gives when it cannot fetch or read an offer passed by reference
  /// (`EudiWallet.resolveCredentialOffer`, which names the issuer "server" for such a link), so the offer screen shows
  /// the same message now that the app fetches the offer itself.
  private static func offerFetchError(for error: Error? = nil) -> WalletError {
    WalletError(
      description: "Credential offer from server cannot be trusted.",
      code: .offerResolutionFailed,
      innerError: error
    )
  }

  /// Refuses an offer link that does not come from a configured issuer (`OfferIssuer`), before anything is fetched:
  /// wallet-kit would otherwise give an unknown issuer the first configured issuer's client settings.
  private func requireConfiguredIssuer(of offerUri: String) throws {
    try OfferIssuer.requireConfigured(
      offerUri: offerUri,
      configuredIssuers: configuredIssuers
    )
  }

  /// The `credential_issuer` of every configured issuer.
  private var configuredIssuers: [String] {
    issuersConfig.values.compactMap(\.config.credentialIssuerURL)
  }

  private func resolveCredentialOptions(
    documentId: String,
    documentTypeIdentifier: DocumentTypeIdentifier?
  ) async -> CredentialOptions {
    if let persisted = await getDocumentCredentialOptions(with: documentId) {
      return persisted
    }
    return walletKitConfig.documentIssuanceConfig.credentialOptions(for: documentTypeIdentifier)
  }

  func getDocumentCredentialOptions(with id: String) async -> CredentialOptions? {
    return try? await wallet.getDocumentCredentialOptions(documentId: id)
  }

  /// Issues from the offer resolved for the same link with the link WalletKit got then, so an issuer cannot change an
  /// offer passed by reference between the check and the issuance; any other link is checked first.
  func issueDocumentsByOfferUrl(
    offerUri: String,
    docTypes: [OfferedDocModel],
    txCodeValue: String?
  ) async throws -> IssuanceResult {
    let offerLink: String
    if let resolvedOfferLink = resolvedOfferLinks[offerUri] {
      offerLink = resolvedOfferLink
    } else {
      offerLink = try await checkedOfferLink(for: offerUri)
    }
    let docTypes = docTypes.map { docType in
      let credentialOptions = walletKitConfig.documentIssuanceConfig.credentialOptions(
        for: docType.documentTypeIdentifier
      )
      return docType.copy(
        credentialOptions: credentialOptions,
        keyOptions: walletKitConfig.keyOptions
      )
    }

    let response = try await wallet.issueDocumentsByOfferUrl(
      offerUri: offerLink,
      docTypes: docTypes,
      txCodeValue: txCodeValue
    )
    await scheduleDeferredRequests(for: response.documents)
    await reconcileRegistrations()
    return IssuanceResult(
      documents: response.documents,
      issuerRegistration: makeIssuerRegistration(
        policy: response.wrpIssuerPolicy,
        warnings: response.wrpIssuerWarnings
      )
    )
  }

  /// Deletes every document and updates the Digital Credential API registrations, also when the deletion fails
  /// part way, so a document that is gone is no longer offered.
  /// With the documents go every document's records (`deleteRecords(of:)`); the history stays.
  /// Waits for any deferred request under way first, so no credential arrives after the documents are gone.
  func clearAllDocuments() async throws {
    await deferredRequestGate.beginClearing()
    do {
      try await clearAllStoredDocuments()
      await deferredRequestGate.endClearing()
    } catch {
      await deferredRequestGate.endClearing()
      throw error
    }
  }

  /// Waits for a deferred request under way for the document first, so its credential can't bring it back.
  func deleteDocument(with id: String, status: DocumentStatus) async throws {
    await deferredRequestGate.beginDeletion(of: id)
    do {
      try await deleteStoredDocument(with: id, status: statusToDelete(id: id, requested: status))
      await deferredRequestGate.endDeletion(of: id)
    } catch {
      await deferredRequestGate.endDeletion(of: id)
      throw error
    }
  }

  private func clearAllStoredDocuments() async throws {
    do {
      try await wallet.deleteAllDocuments()
    } catch {
      await reconcileRegistrations()
      throw error
    }
    unseenIssuedDeferredDocumentIds.removeAll()
    failedDeferredRequestIds.removeAll()
    try? await revokedDocumentStorageController.deleteAll()
    try? await statusRefreshFailureStorageController.deleteAll()
    try? await bookmarkStorageController.deleteAll()
    try? await failedReIssuedDocStorageController.deleteAll()
    try? await deferredIssuanceStorageController.deleteAll()
    await reconcileRegistrations()
  }

  private func deleteStoredDocument(with id: String, status: DocumentStatus) async throws {
    try await wallet.deleteDocument(id: id, status: status)
    unseenIssuedDeferredDocumentIds.remove(id)
    failedDeferredRequestIds.remove(id)
    do {
      try await deleteRecords(of: id)
    } catch {
      await reconcileRegistrations()
      throw error
    }
    await reconcileRegistrations()
  }

  /// A deferred document whose credential arrived while its deletion waited is now issued, under the same id.
  private func statusToDelete(id: String, requested: DocumentStatus) -> DocumentStatus {
    guard
      requested == .deferred,
      !fetchDeferredDocuments().contains(where: { $0.id == id }),
      fetchDocument(with: id) != nil
    else {
      return requested
    }
    return .issued
  }

  func loadDocuments() async throws {
    _ = try await wallet.loadAllDocuments()
  }

  func hasStoredDocuments() throws -> Bool {
    try StoredDocumentPresence(
      serviceName: configLogic.keyChainConfig.documentStorageServiceName,
      accessGroup: configLogic.keyChainConfig.keychainAccessGroup
    ).hasDocuments()
  }

  /// The registration validator is shared with remote presentations, and wallet-kit clears it for a Bluetooth request
  /// only once a registration certificate is validated, so it is cleared here first: a request that fails before
  /// that does not show the previous party's registration.
  func startProximityPresentation() async -> ProximitySessionCoordinator {
    await self.stopPresentation()
    await wallet.wrpRegistrationValidator.resetValidations()
    let session = await wallet.beginPresentation(flow: .ble)
    let proximitySessionCoordinator = await makeProximitySessionCoordinator(with: session)
    await self.sessionCoordinatorHolder.setActiveProximityCoordinator(proximitySessionCoordinator)
    return proximitySessionCoordinator
  }

  func startSameDevicePresentation(deepLink: URLComponents) async -> RemoteSessionCoordinator {
    await self.startRemotePresentation(
      urlString: decodeDeeplink(
        link: deepLink
      ) ?? ""
    )
  }

  func startCrossDevicePresentation(urlString: String) async -> RemoteSessionCoordinator {
    await self.startRemotePresentation(urlString: urlString)
  }

  func stopPresentation() async {
    await self.sessionCoordinatorHolder.clear()
  }

  func stopRemotePresentation(_ coordinator: RemoteSessionCoordinator) async {
    await self.sessionCoordinatorHolder.clearRemoteCoordinator(coordinator)
  }

  func stopProximityPresentation(_ coordinator: ProximitySessionCoordinator) async {
    await self.sessionCoordinatorHolder.clearProximityCoordinator(coordinator)
  }

  func fetchAllDocuments() async -> [any DocClaimsDecodable] {
    return fetchIssuedDocuments() + fetchDeferredDocuments().transformToDeferredDecodables()
  }

  func fetchDeferredDocuments() -> [WalletStorage.Document] {
    return wallet.storage.deferredDocuments
  }

  func fetchIssuedDocuments() -> [any DocClaimsDecodable] {
    return wallet.storage.docModels
  }

  func fetchIssuedDocuments(with types: [DocumentTypeIdentifier]) -> [any DocClaimsDecodable] {
    return wallet.storage.docModels
      .filter({ types.map { $0.rawValue }.contains($0.docType) })
  }

  func fetchMainPidDocument() -> (any DocClaimsDecodable)? {
    return fetchIssuedDocuments(with: [DocumentTypeIdentifier.mDocPid, DocumentTypeIdentifier.sdJwtPid])
      .sorted { $0.createdAt > $1.createdAt }.last
  }

  func fetchDocument(with id: String) -> (any DocClaimsDecodable)? {
    wallet.storage.getDocumentModel(id: id)
  }

  func fetchDocuments(with ids: [String]) -> [any DocClaimsDecodable] {
    fetchIssuedDocuments().filter { ids.contains($0.id) }
  }

  func issueDocuments(
    issuerId: String,
    identifiers: [String],
    docTypeIdentifier: DocumentTypeIdentifier
  ) async throws -> IssuanceResult {
    let credentialOptions = walletKitConfig.documentIssuanceConfig.credentialOptions(for: docTypeIdentifier)

    let response = try await wallet.issueDocuments(
      issuerName: issuerId,
      configuration: identifiers.map {
        DocumentIssuanceConfiguration(
          docTypeIdentifier: .identifier($0),
          credentialOptions: credentialOptions,
          keyOptions: walletKitConfig.keyOptions
        )
      }
    )
    await scheduleDeferredRequests(for: response.documents)
    await reconcileRegistrations()
    return IssuanceResult(
      documents: response.documents,
      issuerRegistration: makeIssuerRegistration(
        policy: response.wrpIssuerPolicy,
        warnings: response.wrpIssuerWarnings
      )
    )
  }

  private func makeIssuerRegistration(
    policy: WrpRegistrationPolicy?,
    warnings: [String: [RegistrationPolicyViolation]]?
  ) -> IssuerRegistration? {
    Self.makeIssuerRegistration(policy: policy, warnings: warnings, isRegistrationChecked: isRegistrationChecked)
  }

  /// The one rule deciding whether an issuer's registration lets an issuance through, as the Android wallet's
  /// `isBlockedForIssuance`: with the registration check on, anything short of a verified registration refuses,
  /// whatever `wrprcVciTrustPolicy` says, a registration that was never established included (a certificate that
  /// cannot be decoded under `.warning`). With the check off nothing is evaluated and nothing refuses.
  static func makeIssuerRegistration(
    policy: WrpRegistrationPolicy?,
    warnings: [String: [RegistrationPolicyViolation]]?,
    isRegistrationChecked: Bool
  ) -> IssuerRegistration? {

    guard isRegistrationChecked else { return nil }

    guard let policy else { return .blocked(reason: .notRegisteredAsProvider) }

    let raised = (warnings ?? [:]).values.flatMap { $0 }

    if raised.contains(where: { if case .credentialNotCovered = $0.reason { true } else { false } }) {
      return .blocked(reason: .attestationNotRegistered)
    }

    guard raised.isEmpty else { return .blocked(reason: .notRegisteredAsProvider) }

    return .verified(
      details: RegistrationDetails(
        tradeName: policy.name ?? policy.sub,
        uniqueId: policy.sub,
        logoUrl: nil,
        intendedUse: policy.purpose?.localizedValue,
        privacyPolicyUrl: policy.privacyPolicy.flatMap { URL(string: $0) },
        serviceDescription: policy.srvDescription?.localizedValue
      )
    )
  }

  /// A renewed document keeps the original's bookmark, as on Android. A bookmark that cannot be copied
  /// does not fail the renewal.
  func reIssueDocument(identifier: String, isBackgroundOperation: Bool) async throws -> WalletStorage.Document {
    try await refuseReIssueIfBlocked(identifier)
    let document = fetchDocument(with: identifier)
    let isBookmarked = await isDocumentBookmarked(with: identifier)

    if isRegistrationChecked {
      guard
        let issuerId = document?.credentialIssuerIdentifier,
        let configId = document?.configurationIdentifier
      else {
        throw RegistrationRefusedError()
      }
      if case .blocked = try await getIssuerRegistration(issuerId: issuerId, configIds: [configId]) {
        throw RegistrationRefusedError()
      }
    }

    let credentialOptions = await resolveCredentialOptions(
      documentId: identifier,
      documentTypeIdentifier: document?.documentTypeIdentifier
    )
    let response: IssuerResponse
    do {
      response = try await wallet.reissueDocument(
        documentId: identifier,
        credentialOptions: credentialOptions,
        keyOptions: walletKitConfig.keyOptions,
        backgroundOnly: isBackgroundOperation
      )
    } catch let error as WalletError where error.code == .reissuanceConfigurationMismatch {
      throw WalletCoreError.reIssuanceTypeChanged
    }
    guard let document = response.documents.first else {
      throw WalletCoreError.unableToIssueAndStore
    }
    await bookmarkStorageController.carryBookmark(wasBookmarked: isBookmarked, to: response.documents.map(\.id))
    if !response.documents.contains(where: { $0.id == identifier }) {
      try? await deleteRecords(of: identifier, keepingRevocationRecord: true)
    }
    await scheduleDeferredRequests(for: response.documents)
    await reconcileRegistrations()
    return document
  }

  /// Records whether the request failed (`fetchFailedDeferredDocumentIds()`). A deletion, a cancelled check or a
  /// failure of the wallet itself (`DeferredRequestFailure.local`) isn't a failed request.
  func requestDeferredIssuance(with doc: WalletStorage.Document) async throws -> any DocClaimsDecodable {
    do {
      let document = try await requestDeferredIssuanceInGate(with: doc)
      failedDeferredRequestIds.remove(doc.id)
      return document
    } catch {
      if !(error is DeferredDocumentDeletedError), !Task.isCancelled, DeferredRequestFailure(error) != .local {
        failedDeferredRequestIds.insert(doc.id)
      }
      throw error
    }
  }

  private func requestDeferredIssuanceInGate(with doc: WalletStorage.Document) async throws -> any DocClaimsDecodable {
    guard fetchDeferredDocuments().contains(where: { $0.id == doc.id }) else {
      throw DeferredDocumentDeletedError()
    }
    guard
      let metadata = DocMetadata(from: doc.metadata)
    else {
      throw WalletCoreError.missingMetadata
    }
    guard await deferredRequestGate.beginRequest(for: doc.id) else {
      throw DeferredDocumentDeletedError()
    }
    guard fetchDeferredDocuments().contains(where: { $0.id == doc.id }) else {
      await deferredRequestGate.endRequest(for: doc.id)
      throw DeferredDocumentDeletedError()
    }
    do {
      let document = try await requestDeferredCredential(for: doc, metadata: metadata)
      await deferredRequestGate.endRequest(for: doc.id)
      return document
    } catch {
      await deferredRequestGate.endRequest(for: doc.id)
      throw error
    }
  }

  /// Runs while the gate holds a deletion of the document back. A deletion that started meanwhile wins: the
  /// answer is dropped, and the deletion then removes the document, issued or not.
  private func requestDeferredCredential(
    for doc: WalletStorage.Document,
    metadata: DocMetadata
  ) async throws -> any DocClaimsDecodable {
    let lastInterval = try await lastDeferredInterval(of: doc)
    try await postponeNextDeferredRequest(for: doc.id, lastInterval: lastInterval)
    let credentialOptions = await resolveCredentialOptions(
      documentId: doc.id,
      documentTypeIdentifier: doc.documentTypeIdentifier
    )
    let result: WalletStorage.Document
    do {
      result = try await wallet.requestDeferredIssuance(
        issuerName: metadata.credentialIssuerIdentifier,
        deferredDoc: doc,
        credentialOptions: credentialOptions,
        keyOptions: walletKitConfig.keyOptions
      )
    } catch {
      if await deferredRequestGate.isDeleting(doc.id) {
        throw DeferredDocumentDeletedError()
      }
      throw error
    }
    if await deferredRequestGate.isDeleting(doc.id) {
      throw DeferredDocumentDeletedError()
    }
    if result.isDeferred {
      try await scheduleNextDeferredRequest(
        for: doc.id,
        interval: result.deferredIssuanceInterval,
        lastInterval: lastInterval
      )
      return result.transformToDeferredDecodable()
    } else if let issued = fetchDocument(with: result.id) {
      try? await deferredIssuanceStorageController.delete(doc.id)
      recordUnseenIssuedDeferredDocument(result.id)
      if result.id != doc.id {
        try? await deleteRecords(of: doc.id)
      }
      await reconcileRegistrations()
      return issued
    } else {
      throw WalletCoreError.unableFetchDocument
    }
  }

  /// Adds an entry for each deferred document WalletKit returned. A failed write doesn't fail
  /// the issuance; the document is already stored.
  /// Also wakes the deferred work manager, which adds the entry itself if the write failed.
  private func scheduleDeferredRequests(for documents: [WalletStorage.Document]) async {
    let entries = deferredIssuanceSchedule.entries(for: documents, at: Date())
    guard !entries.isEmpty else { return }
    try? await deferredIssuanceStorageController.store(entries)
    NotificationCenter.default.post(name: .deferredIssuanceEntered, object: nil)
  }

  /// The entry's last interval, or the document's own when the entry has none or there is no entry yet. Any other read
  /// error throws `DeferredEntryStorageError`.
  private func lastDeferredInterval(of doc: WalletStorage.Document) async throws -> TimeInterval? {
    let entry: DeferredIssuance?
    do {
      entry = try await deferredIssuanceStorageController.retrieve(doc.id)
    } catch logic_storage.StorageError.itemNotFound {
      entry = nil
    } catch {
      throw DeferredEntryStorageError()
    }
    return entry?.interval ?? doc.deferredIssuanceInterval
  }

  /// Runs inside the request gate, so a deletion waiting for this request removes the entry afterwards and none is
  /// left without its document. The answer then replaces the entry, or its deletion removes it. Nothing is asked if
  /// it can't be written.
  private func postponeNextDeferredRequest(for id: String, lastInterval: TimeInterval?) async throws {
    try await writeDeferredEntry(
      deferredIssuanceSchedule.beforeRequest(identifier: id, lastInterval: lastInterval, at: Date())
    )
  }

  /// WalletKit doesn't persist the interval of a "still pending" response, so the wallet keeps it in its own entry.
  /// When the answer has none, `lastInterval` is waited.
  private func scheduleNextDeferredRequest(
    for id: String,
    interval: TimeInterval?,
    lastInterval: TimeInterval?
  ) async throws {
    try await writeDeferredEntry(
      deferredIssuanceSchedule.stillPending(identifier: id, interval: interval, lastInterval: lastInterval, at: Date())
    )
  }

  private func writeDeferredEntry(_ entry: DeferredIssuance) async throws {
    do {
      try await deferredIssuanceStorageController.update(entry)
    } catch {
      throw DeferredEntryStorageError()
    }
  }

  private var deferredIssuanceSchedule: DeferredIssuanceSchedule {
    DeferredIssuanceSchedule(config: walletKitConfig.deferredIssuanceConfig)
  }

  /// Deletes the records the wallet keeps for a document: its deferred request, revocation record, refresh failure,
  /// bookmark and failed re-issue, as Android's `deleteDocumentRecords` does for the records it keeps; its history
  /// stays, a legal record. The deferred request goes first, so no request entry outlives a deletion that fails part
  /// way. After a re-issue the original's revocation record stays until the check after the re-issue has read it.
  private func deleteRecords(of id: String, keepingRevocationRecord: Bool = false) async throws {
    try await deferredIssuanceStorageController.delete(id)
    if !keepingRevocationRecord {
      try await revokedDocumentStorageController.delete(id)
    }
    try await statusRefreshFailureStorageController.delete(id)
    try await bookmarkStorageController.delete(id)
    try await failedReIssuedDocStorageController.delete(id)
  }

  /// Nil in builds that write no log file, so Settings offers no "Retrieve logs".
  func retrieveLogFileUrl() -> URL? {
    guard
      let logFileName = walletKitConfig.logFileName,
      let url = try? EudiWallet.getLogFileURL(logFileName)
    else {
      return nil
    }
    if url.isFileURL {
      let directoryUrl = url.deletingLastPathComponent()
      if !FileManager.default.fileExists(atPath: directoryUrl.path) {
        try? FileManager.default.createDirectory(
          at: directoryUrl,
          withIntermediateDirectories: true
        )
      }
      if !FileManager.default.fileExists(atPath: url.path) {
        FileManager.default.createFile(atPath: url.path, contents: Data())
      }
    }
    return url
  }

  func resumePendingIssuance(pendingDoc: WalletStorage.Document, webUrl: URL?) async throws -> WalletStorage.Document {
    guard
      let metadata = DocMetadata(from: pendingDoc.metadata)
    else {
      throw WalletCoreError.missingMetadata
    }
    let credentialOptions = await resolveCredentialOptions(
      documentId: pendingDoc.id,
      documentTypeIdentifier: pendingDoc.documentTypeIdentifier
    )
    let document = try await wallet.resumePendingIssuance(
      issuerName: metadata.credentialIssuerIdentifier,
      pendingDoc: pendingDoc,
      webUrl: webUrl,
      credentialOptions: credentialOptions,
      keyOptions: walletKitConfig.keyOptions
    )
    await scheduleDeferredRequests(for: [document])
    await reconcileRegistrations()
    return document
  }

  func storeDynamicIssuancePendingUrl(with url: URL) {
    keyChainController.storeValue(
      key: KeyIdentifier.dynamicIssuancePendingUrl,
      value: url.absoluteString
    )
  }

  func getDynamicIssuancePendingData() async -> DynamicIssuancePendingData? {

    guard
      let urlString = keyChainController.getValue(key: KeyIdentifier.dynamicIssuancePendingUrl),
      let url = urlString.toCompatibleUrl()
    else {
      return nil
    }

    keyChainController.removeObject(
      key: KeyIdentifier.dynamicIssuancePendingUrl
    )

    guard let pendingDoc = wallet.storage.pendingDocuments.last else {
      return nil
    }

    return .init(pendingDoc: pendingDoc, url: url)
  }

  func getScopedDocuments() async -> ScopedDocumentsResult {

    let issuersConfig = walletKitConfig.issuersConfig
    let uiCulture = Locale.current.systemLanguageCode

    return await withTaskGroup(of: Result<[ScopedDocument], Error>.self) { group in
      for (issuerName, orderedVciConfig) in issuersConfig {
        group.addTask {
          do {
            let metadata = try await self.wallet.getIssuerMetadata(issuerName: issuerName)
            return .success(
              metadata.credentialsSupported.compactMap { credential in
                switch credential.value {
                case .msoMdoc(let config):
                  let id = DocumentTypeIdentifier(rawValue: config.docType)
                  return ScopedDocument(
                    name: config.credentialMetadata?.display.getName(uiCulture: uiCulture, fallback: credential.key.value) ?? credential.key.value,
                    issuer: metadata.credentialIssuerIdentifier.url.host.ifNilOrEmpty { issuerName },
                    order: orderedVciConfig.order,
                    configId: credential.key.value,
                    isPid: id == .mDocPid,
                    docTypeIdentifier: id
                  )

                case .sdJwtVc(let config):
                  guard let vct = config.vct else { return nil }
                  let id = DocumentTypeIdentifier(rawValue: vct)
                  return ScopedDocument(
                    name: config.credentialMetadata?.display.getName(uiCulture: uiCulture, fallback: credential.key.value) ?? credential.key.value,
                    issuer: metadata.credentialIssuerIdentifier.url.host.ifNilOrEmpty { issuerName },
                    order: orderedVciConfig.order,
                    configId: credential.key.value,
                    isPid: id == .sdJwtPid,
                    docTypeIdentifier: id
                  )

                default:
                  return nil
                }
              }
            )
          } catch {
            return .failure(error)
          }
        }
      }

      var documents: [ScopedDocument] = []
      var errors: [Error] = []
      for await result in group {
        switch result {
        case .success(let docs): documents.append(contentsOf: docs)
        case .failure(let error): errors.append(error)
        }
      }
      return ScopedDocumentsResult(
        documents: documents,
        errors: errors,
        totalIssuers: issuersConfig.count
      )
    }
  }

  func isDocumentLowOnCredentials(document: (any DocClaimsDecodable)?) -> Bool {
    if let document, let documentRemainingCredentials = document.credentialsUsageCounts?.remaining {
      return document.credentialPolicy == CredentialPolicy.oneTimeUse && documentRemainingCredentials <= 1
    } else {
      return false
    }
  }
  func getIssuerRegistration(for offer: OfferedIssuanceModel) async -> IssuerRegistration? {
    makeIssuerRegistration(
      policy: offer.wrpVciRegistrationPolicy,
      warnings: offer.wrpVciWarnings
    )
  }

  func getIssuerRegistration(issuerId: String, configIds: [String]) async throws -> IssuerRegistration? {
    guard isRegistrationChecked else { return nil }
    do {
      let response = try await wallet.resolveIssuerRegistration(
        issuerName: issuerId,
        credentialConfigurationIds: configIds
      )
      return makeIssuerRegistration(
        policy: response.wrpIssuerPolicy,
        warnings: response.wrpIssuerWarnings
      )
    } catch {
      if error.isTrustBlocked { return .blocked(reason: .notRegisteredAsProvider) }
      throw error
    }
  }

  func getVerifierRegistrationForFailedRequest() async -> RelyingPartyRegistration? {

    guard let policy = await wallet.wrpRegistrationValidator.wrpVpRegistrationPolicy else {
      return nil
    }

    return makeVerifierRegistration(
      policy: policy,
      trustViolations: [],
      overaskedClaims: [],
      verifierName: nil,
      verifierIsTrusted: false
    )
  }

  func getDocumentCategories() -> DocumentCategories {
    let sorted = walletKitConfig.documentsCategories.sorted { $0.key.order < $1.key.order }
    return DocumentCategories(uniqueKeysWithValues: sorted)
  }

  func getVerifierRegistration(
    policy: WrpRegistrationPolicy?,
    trustViolations: [String],
    overaskedClaims: [OveraskedClaim],
    verifierName: String?,
    verifierIsTrusted: Bool,
    isNotBoundToRequester: Bool,
    transactionIdentifier: String
  ) async -> RelyingPartyRegistration {
    let registration = makeVerifierRegistration(
      policy: policy,
      trustViolations: trustViolations,
      overaskedClaims: overaskedClaims,
      verifierName: verifierName,
      verifierIsTrusted: verifierIsTrusted
    )
    await registrationCheckProvider.record(
      RecordedRegistrationCheck(
        status: registration.registration,
        isNotBoundToRequester: isNotBoundToRequester,
        isRequesterAuthenticated: verifierIsTrusted
      ),
      for: transactionIdentifier
    )
    return registration
  }

  /// The outcome is recorded for the history entry wallet-kit writes when the presentation ends, as on Android.
  private func makeVerifierRegistration(
    policy: WrpRegistrationPolicy?,
    trustViolations: [String],
    overaskedClaims: [OveraskedClaim],
    verifierName: String?,
    verifierIsTrusted: Bool
  ) -> RelyingPartyRegistration {

    let unregistered = RelyingPartyRegistration(
      name: verifierName,
      uniqueId: nil,
      isVerified: verifierIsTrusted,
      logoUrl: nil,
      registration: .notSupported
    )

    guard isRegistrationChecked else { return unregistered }

    guard let policy else {
      return trustViolations.isEmpty ? unregistered : RelyingPartyRegistration(
        name: verifierName,
        uniqueId: nil,
        isVerified: verifierIsTrusted,
        logoUrl: nil,
        registration: .notVerified(details: nil)
      )
    }

    let privacyPolicyUrl = policy.privacyPolicy.flatMap { URL(string: $0) }

    let subjectDetails = RegistrationDetails(
      tradeName: policy.name ?? policy.sub,
      uniqueId: policy.sub,
      logoUrl: nil,
      intendedUse: policy.purpose?.localizedValue,
      privacyPolicyUrl: privacyPolicyUrl,
      serviceDescription: policy.srvDescription?.localizedValue
    )

    let status: RegistrationStatus = trustViolations.isEmpty
    ? .verified(details: subjectDetails, overaskedClaims: overaskedClaims)
    : .notVerified(details: subjectDetails)

    return RelyingPartyRegistration(
      name: status.resolveRequesterName(
        registrationName: policy.name,
        accessCertificateName: verifierName
      ),
      uniqueId: policy.sub,
      isVerified: verifierIsTrusted,
      logoUrl: nil,
      registration: status
    )
  }

  func isDocumentBookmarked(with id: String) async -> Bool {
    return await (try? bookmarkStorageController.retrieve(id)) != nil
  }

  func storeBookmarkedDocument(with id: String) async throws {
    try await bookmarkStorageController.store(.init(identifier: id))
  }

  func removeBookmarkedDocument(with id: String) async throws {
    try await bookmarkStorageController.delete(id)
  }

  func fetchTransactionLog(with id: String) async throws -> TransactionLogDomain {
    guard
      let storedLog = try? await self.transactionLogStorageController.retrieve(id),
      let log = storedLog.toTransactionLogDomain(
        transactionDataTypes: walletKitConfig.supportedTransactionDataTypes
      )
    else {
      throw WalletCoreError.unableToFetchTransactionLog
    }
    return log
  }

  func openRecords() async throws {
    try await storageEraseController.openStore()
  }

  func replaceUnreadableRecords() async throws {
    try await storageEraseController.replaceUnreadableStore()
  }

  func deleteAllRecords() async throws {
    try? await transactionLogStorageController.deleteAll()
    try? await bookmarkStorageController.deleteAll()
    try? await revokedDocumentStorageController.deleteAll()
    try? await failedReIssuedDocStorageController.deleteAll()
    try? await statusRefreshFailureStorageController.deleteAll()
    try? await deferredIssuanceStorageController.deleteAll()
    try await storageEraseController.eraseStore()
  }

  func fetchTransactionLogRevision() async -> String {
    await transactionLogStorageController.retrieveRevision()
  }

  func fetchTransactionLogs() async throws -> [TransactionLogDomain] {
    guard
      let storedLogs = try? await self.transactionLogStorageController.retrieveAllLogs()
    else {
      throw WalletCoreError.unableToFetchTransactionLog
    }
    var logs: [TransactionLogDomain] = []
    for storedLog in storedLogs {
      guard let entry = storedLog.toTransactionEntry() else {
        try? await self.transactionLogStorageController.delete(storedLog.identifier)
        continue
      }
      guard
        let log = entry.toTransactionLogDomain(
          id: storedLog.identifier,
          parentPresentationId: storedLog.parentPresentationId,
          transactionDataTypes: walletKitConfig.supportedTransactionDataTypes
        )
      else {
        continue
      }
      logs.append(log)
    }
    return logs
  }

  func deleteTransactionLog(with id: String) async throws {
    let actions = (try? await self.transactionLogStorageController.retrieve(parentPresentationId: id)) ?? []
    for action in actions {
      try await self.transactionLogStorageController.delete(action.identifier)
    }
    try await self.transactionLogStorageController.delete(id)
  }

  func fetchPresentationActions(parentPresentationId: String) async throws -> [TransactionLogDomain] {
    let storedActions = try await self.transactionLogStorageController.retrieve(parentPresentationId: parentPresentationId)
    return storedActions
      .compactMap { $0.toTransactionLogDomain() }
      .filter { $0.parentPresentationId == parentPresentationId }
      .sorted { $0.time > $1.time }
  }

  func recordDataDeletionRequest(for presentation: TransactionLogDomain.Presentation, contactUrl: URL) async throws {
    try await recordPresentationAction(
      parentPresentationId: presentation.id,
      entry: presentation.toDataDeletionRequestEntry(id: UUID().uuidString, time: Date()),
      channel: TransactionActionChannel(url: contactUrl)
    )
  }

  func recordDpaReport(for presentation: TransactionLogDomain.Presentation, contactUrl: URL) async throws {
    try await recordPresentationAction(
      parentPresentationId: presentation.id,
      entry: presentation.toDpaReportEntry(id: UUID().uuidString, time: Date()),
      channel: TransactionActionChannel(url: contactUrl)
    )
  }

  private func recordPresentationAction(
    parentPresentationId: String,
    entry: TransactionEntry,
    channel: TransactionActionChannel?
  ) async throws {
    guard
      !parentPresentationId.isEmpty,
      parentPresentationId != entry.transactionIdentifier,
      let parent = try? await self.transactionLogStorageController.retrieve(parentPresentationId),
      parent.parentPresentationId == nil,
      case .presentation? = parent.toTransactionEntry()
    else {
      throw WalletCoreError.unableToRecordTransactionAction
    }
    try await self.transactionLogStorageController.store(
      entry.toTransactionLogStorage(parentPresentationId: parentPresentationId, actionChannel: channel)
    )
  }

  func fetchRevokedDocumentStatuses() async throws -> [String: DocumentRevocationStatus] {
    try await revokedDocumentStorageController.retrieveRevocationStatuses()
  }

  func storeRevokedDocuments(with statuses: [String: DocumentRevocationStatus]) async throws {
    try await revokedDocumentStorageController.store(
      statuses.map { .init(identifier: $0.key, status: $0.value.rawValue) }
    )
    await reconcileRegistrations()
  }

  /// The registrations are brought in line once, also when a record in between could not be removed.
  func removeRevokedDocuments(with ids: [String]) async throws {
    do {
      for id in ids {
        try await revokedDocumentStorageController.delete(id)
      }
    } catch {
      await reconcileRegistrations()
      throw error
    }
    await reconcileRegistrations()
  }

  func fetchStatusRefreshFailures() async throws -> Set<String> {
    try await statusRefreshFailureStorageController.retrieveIdentifiers()
  }

  func storeStatusRefreshFailures(ids: [String]) async throws {
    try await statusRefreshFailureStorageController.store(ids.map { StatusRefreshFailure(identifier: $0) })
  }

  func removeStatusRefreshFailures(ids: [String]) async throws {
    for id in ids {
      try await statusRefreshFailureStorageController.delete(id)
    }
  }

  func hasStatusRefreshFailure(with id: String) async -> Bool {
    (try? await statusRefreshFailureStorageController.retrieve(id)) != nil
  }

  func getDocumentRevocationStatus(with id: String) async -> DocumentRevocationStatus? {
    guard let record = try? await revokedDocumentStorageController.retrieve(id) else { return nil }
    return record.revocationStatus
  }

  func getDocumentStatus(
    for statusList: MdocDataModel18013.StatusList,
    docType: String
  ) async throws -> CredentialStatus {
    return try await wallet.getDocumentStatus(for: statusList, docType: docType)
  }

  func storeFailedReIssuedDocuments(ids: [String]) async throws {
    try await self.failedReIssuedDocStorageController.store(ids.map { .init(identifier: $0) })
  }

  func removeAllFailedReIssuedDocuments() async throws {
    try await failedReIssuedDocStorageController.deleteAll()
  }

  func hasReIssuanceFailure(with id: String) async -> Bool {
    (try? await failedReIssuedDocStorageController.retrieve(id)) != nil
  }

  func fetchFailedDeferredDocumentIds() async -> Set<String> {
    let entries = (try? await deferredIssuanceStorageController.retrieveAllEntries()) ?? []
    let stoppedIds = entries.filter { $0.state == .failed || $0.state == .untrusted }.map(\.identifier)
    return Set(stoppedIds).union(failedDeferredRequestIds)
  }

  func markIssuedDeferredDocumentsSeen(_ ids: Set<String>) async -> Set<String> {
    let unseen = unseenIssuedDeferredDocumentIds.intersection(ids)
    unseenIssuedDeferredDocumentIds.subtract(unseen)
    return unseen
  }

  /// Internal so tests can add one without a deferred request.
  func recordUnseenIssuedDeferredDocument(_ id: String) {
    unseenIssuedDeferredDocumentIds.insert(id)
  }

  func refreshUsageCounters() async throws {
    try await wallet.refreshUsageCounters()
  }
}

extension WalletKitControllerImpl {

  func issuerLogoOrigins() -> IssuerLogoOrigins {
    IssuerLogoOrigins(
      logoOriginsByIssuer: Dictionary(
        issuersConfig.values.compactMap { vciConfig in
          vciConfig.config.credentialIssuerURL.map { ($0, vciConfig.logoOrigins) }
        },
        uniquingKeysWith: +
      )
    )
  }

  /// Deletes the log file a debug build or an earlier build left, as the Android wallet does.
  static func removeLogFileOfAnEarlierBuild() {
    guard let url = try? EudiWallet.getLogFileURL(WalletKitConfigImpl.debugLogFileName) else { return }
    try? FileManager.default.removeItem(at: url)
  }

  /// Registers the issued documents for the Digital Credential API, leaving out every document with a
  /// revocation record (revoked, suspended or unrecognised), as the Android wallet does. When the records cannot be
  /// read, or the user has turned the offering off, nothing is registered.
  /// Each process serializes its passes. After applying a snapshot, it rereads the shared state so a concurrent
  /// update from the app or extension can be applied before the pass finishes.
  /// The pass has a task of its own: an issuance the user left may have stored a document before it was cancelled.
  func reconcileRegistrations() async {
    guard #available(iOS 26.0, *) else { return }
    await Task {
      await registrationRunner.run { await self.reconcileRegistrationsOnce() }
      await registrationRunner.waitUntilIdle()
    }.value
  }

  private func reconcileRegistrationsOnce() async {
    await DocumentRegistrationUpdate.reconcile(
      snapshot: {
        await DocumentRegistrationUpdate.snapshot(
          isOffering: self.prefsController.getBool(forKey: .offerDocumentsToApps),
          blockedDocumentIds: { Set(try await self.fetchRevokedDocumentStatuses().keys) },
          candidates: { try await self.registrationCandidates() }
        )
      },
      apply: { await self.documentRegistrationManager.reconcile(desired: $0) }
    )
  }

  /// Reads the shared store so a long-lived extension never registers a document from a stale WalletKit cache.
  private func registrationCandidates() async throws -> [RegistrationDescriptor] {
    let documents = try await documentStorageService.loadDocuments(status: .issued) ?? []
    return documents.compactMap { document -> RegistrationDescriptor? in
      guard let model = StorageManager.toClaimsModel(doc: document, uiCulture: wallet.eudiWalletConfig.uiCulture) else {
        return nil
      }
      return RegistrationDescriptor(
        documentIdentifier: model.id,
        documentType: model.docType,
        isSDJWT: document.docDataFormat == .sdjwt,
        invalidationDate: model.validUntil
      )
    }
  }
}

private extension WalletKitControllerImpl {

  func decodeDeeplink(link: URLComponents) -> String? {
    link.removeSchemeFromComponents()?.string
  }

  func startRemotePresentation(urlString: String) async -> RemoteSessionCoordinator {
    await self.stopPresentation()

    let data = urlString.data(using: .utf8) ?? Data()

    wallet.openID4VpConfig = openID4VpConfig

    let session = await wallet.beginPresentation(flow: .openid4vp(qrCode: data))
    let remoteSessionCoordinator = await makeRemoteSessionCoordinator(with: session)
    await self.sessionCoordinatorHolder.setActiveRemoteCoordinator(remoteSessionCoordinator)
    return remoteSessionCoordinator
  }

  @MainActor
  func makeRemoteSessionCoordinator(with session: PresentationSession) -> RemoteSessionCoordinator {
    DIGraph.shared.resolver.force(RemoteSessionCoordinator.self, argument: session)
  }

  @MainActor
  func makeProximitySessionCoordinator(with session: PresentationSession) -> ProximitySessionCoordinator {
    DIGraph.shared.resolver.force(ProximitySessionCoordinator.self, argument: session)
  }
}
