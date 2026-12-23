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
import logic_business
import EudiWalletKit
import EudiEtsi1196x2
import MdocDataModel18013
import struct OpenID4VP.SupportedTransactionDataType

protocol WalletKitConfig: Sendable {

  /**
   * VCI Configuration, keyed by issuer host.
   *
   * `allowPlainJwtProof` is set per issuer and defaults to `false`, which keeps the HAIP-compliant
   * proof policy: only attested proofs (`attestation`, or `jwt` with key attestation) are sent.
   * Set it to `true` only for an issuer that does not support key attestation and requires a plain
   * JWT proof; the proof is then bound to a key without wallet attestation, using ES256/ES384/ES512.
   *
   * `encryptionSupportConfig` is set per issuer and keeps wallet-kit's default: with
   * `credentialResponseEncryptionPolicy` `.supported`, the credential request and response are
   * encrypted whenever the issuer's metadata advertises encryption, and sent in plain JSON over TLS
   * otherwise. Set it to `.required` to refuse an issuer that does not support encryption.
   * `ecConfig`, `rsaConfig` and `supportedEncryptionMethods` restrict the key types and methods used.
   */
  var issuersConfig: [String: VciConfig] { get }

  /**
   * Whether the issuer's WRP registration certificate (WRPRC), delivered in the issuer metadata
   * `issuer_info`, is validated during issuance.
   *
   * Requires `trustConfiguration.requireSignedMetadata`, which supplies the WRPAC the certificate
   * is bound to. Note that a missing WRPRC is a hard failure in the OpenID4VCI library, not a
   * warning: enabling this against an issuer that does not publish `issuer_info` fails every
   * issuance.
   */
  var validateIssuerRegistrationCertificate: Bool { get }

  /**
   * VP Configuration
   */
  var vpConfig: OpenId4VpConfiguration { get }

  /**
   * Transaction data types the wallet accepts in an OpenID4VP request.
   *
   * The OpenID4VP library rejects any request carrying `transaction_data` whose type is not
   * listed here, so an empty list rejects every request with transaction data.
   */
  var supportedTransactionDataTypes: [SupportedTransactionDataType] { get }

  /**
   * Trust configuration: ETSI LoTE (List of Trusted Entities) trust sources,
   * verification-context mappings and trust policies used for reader / issuer validation.
   *
   * `revocationPolicy` is set on both trust sources, so that a library default does not change it:
   * `.disabled` for the development trust lists, `.ocspOnly` for the static fallback. Choose a
   * policy for production; see GO_LIVE Trust Store.
   *
   * The ETSI source's `loteSignerTrustAnchors` authenticate the lists' signer: a list whose signing
   * certificate is not one of them and does not chain to one of them is rejected, and with none every
   * list is rejected.
   */
  var trustConfiguration: TrustConfiguration { get }

  /**
   * User authentication required accessing core's secure storage
   */
  var userAuthenticationRequired: Bool { get }

  /**
   * KeyOptions for creating & accessing attestation keys
   */
  var keyOptions: KeyOptions? { get }

  /// The name of the file wallet-kit stores its logs in, written only by debug builds, as the Android wallet's release
  /// builds write no log file: wallet-kit logs issuance and presentation details to it, such as authorization request
  /// URLs, deferred-issuance transaction identifiers and each presentation's session transcript and nonce.
  var logFileName: String? { get }

  /**
   * Document categories
   */
  var documentsCategories: DocumentCategories { get }

  /**
   * Logger For Transactions
   */
  var transactionLogger: TransactionLogger { get }

  /**
   * The interval (in seconds) at which revocations are checked.
   */
  var revocationIntervalSeconds: TimeInterval { get }

  /// How long the factory reset waits for a background check under way to finish before it gives up without
  /// deleting anything, as the Android wallet's `workerStopTimeout`.
  var workerStopTimeoutSeconds: TimeInterval { get }

  /// When deferred credentials are requested again.
  var deferredIssuanceConfig: DeferredIssuanceConfig { get }

  /**
   * Configuration for document issuance, including default rules and specific overrides.
   */
  var documentIssuanceConfig: DocumentIssuanceConfig { get }

  /**
   * Provides the information used to display the wallet's Trust Mark and link to its
   * certification page and the list of certified wallets.
   */
  var trustMarkSource: TrustMarkSource { get }
}

struct WalletKitConfigImpl: WalletKitConfig {

  let configLogic: ConfigLogic
  let transactionLoggerImpl: TransactionLogger
  let walletKitAttestationProvider: WalletKitAttestationProvider
  let prefsController: PrefsController

  init(
    configLogic: ConfigLogic,
    transactionLogger: TransactionLogger,
    walletKitAttestationProvider: WalletKitAttestationProvider,
    prefsController: PrefsController
  ) {
    self.configLogic = configLogic
    self.transactionLoggerImpl = transactionLogger
    self.walletKitAttestationProvider = walletKitAttestationProvider
    self.prefsController = prefsController
  }

  var userAuthenticationRequired: Bool {
    false
  }

  var keyOptions: KeyOptions? {
    KeyOptions(
      curve: .P256,
      secureAreaName: SecureEnclaveSecureArea.name,
      accessControl: .empty
    )
  }

  var validateIssuerRegistrationCertificate: Bool {
    prefsController.getBool(forKey: .validateIssuerRegistrationCertificate)
  }

  var issuersConfig: [String: VciConfig] {

    let openId4VciConfigurations: [VciConfig] = {
      switch configLogic.appBuildVariant {
      case .DEMO:
        return [
          .init(
            config: .init(
              credentialIssuerURL: "https://issuer.eudiw.dev",
              clientId: "eudiw-abca",
              keyAttestationsConfig: .init(
                walletAttestationsProvider: walletKitAttestationProvider,
                popKeyOptions: KeyOptions(
                  secureAreaName: SecureEnclaveSecureArea.name,
                  accessControl: .empty
                )
              ),
              authFlowRedirectionURI: URL(string: "eu.europa.ec.euidi://authorization")!,
              parUsage: .required(authorizationCodeDPoPBinding: true),
              allowPlainJwtProof: false,
              requireDpop: true,
              issuerMetadataPolicy: trustConfiguration.issuerMetadataPolicy,
              validateRegistrationCertificate: validateIssuerRegistrationCertificate,
              encryptionSupportConfig: .init(credentialResponseEncryptionPolicy: .supported)
            ),
            order: 1
          ),
          .init(
            config: .init(
              credentialIssuerURL: "https://issuer-backend.eudiw.dev",
              clientId: "eudiw-abca",
              keyAttestationsConfig: .init(
                walletAttestationsProvider: walletKitAttestationProvider,
                popKeyOptions: KeyOptions(
                  secureAreaName: SecureEnclaveSecureArea.name,
                  accessControl: .empty
                )
              ),
              authFlowRedirectionURI: URL(string: "eu.europa.ec.euidi://authorization")!,
              parUsage: .required(authorizationCodeDPoPBinding: true),
              allowPlainJwtProof: false,
              requireDpop: true,
              issuerMetadataPolicy: trustConfiguration.issuerMetadataPolicy,
              validateRegistrationCertificate: validateIssuerRegistrationCertificate,
              encryptionSupportConfig: .init(credentialResponseEncryptionPolicy: .supported)
            ),
            order: 0,
            logoOrigins: ["https://eudiw.dev"]
          )
        ]
      case .DEV:
        return [
          .init(
            config: .init(
              credentialIssuerURL: "https://ec.dev.issuer.eudiw.dev",
              clientId: "eudiw-abca",
              keyAttestationsConfig: .init(
                walletAttestationsProvider: walletKitAttestationProvider,
                popKeyOptions: KeyOptions(
                  secureAreaName: SecureEnclaveSecureArea.name,
                  accessControl: .empty
                )
              ),
              authFlowRedirectionURI: URL(string: "eu.europa.ec.euidi://authorization")!,
              parUsage: .required(authorizationCodeDPoPBinding: true),
              allowPlainJwtProof: false,
              requireDpop: true,
              issuerMetadataPolicy: trustConfiguration.issuerMetadataPolicy,
              validateRegistrationCertificate: validateIssuerRegistrationCertificate,
              encryptionSupportConfig: .init(credentialResponseEncryptionPolicy: .supported)
            ),
            order: 1
          ),
          .init(
            config: .init(
              credentialIssuerURL: "https://dev.issuer-backend.eudiw.dev",
              clientId: "eudiw-abca",
              keyAttestationsConfig: .init(
                walletAttestationsProvider: walletKitAttestationProvider,
                popKeyOptions: KeyOptions(
                  secureAreaName: SecureEnclaveSecureArea.name,
                  accessControl: .empty
                )
              ),
              authFlowRedirectionURI: URL(string: "eu.europa.ec.euidi://authorization")!,
              parUsage: .required(authorizationCodeDPoPBinding: true),
              allowPlainJwtProof: false,
              requireDpop: true,
              issuerMetadataPolicy: trustConfiguration.issuerMetadataPolicy,
              validateRegistrationCertificate: validateIssuerRegistrationCertificate,
              encryptionSupportConfig: .init(credentialResponseEncryptionPolicy: .supported)
            ),
            order: 0,
            logoOrigins: ["https://eudiw.dev"]
          )
        ]
      }
    }()

    return openId4VciConfigurations.reduce(
      into: [String: VciConfig]()
    ) { dict, config in
      guard
        let issuer = config.config.credentialIssuerURL,
        let url = URL(string: issuer),
        let host = url.host
      else {
        return
      }
      dict[host] = config
    }
  }

  var vpConfig: OpenId4VpConfiguration {
    .init(
      clientIdSchemes: [.x509SanDns, .x509Hash],
      supportedTransactionDataTypes: supportedTransactionDataTypes,
      validateRegistrationCertificate: validateIssuerRegistrationCertificate
    )
  }

  var supportedTransactionDataTypes: [SupportedTransactionDataType] {
    [.qesApprovalRequest, .qesRequest]
  }

  var trustConfiguration: TrustConfiguration {
    let loteLocations = SupportedLists<NSString>(
      pidProviders: "https://trustedlist.serviceproviders.eudiw.dev/LOTE/json/PIDProviders.jwt",
      walletProviders: nil,
      wrpacProviders: "https://trustedlist.serviceproviders.eudiw.dev/LOTE/json/WRPACProviders.jwt",
      wrprcProviders: "https://trustedlist.serviceproviders.eudiw.dev/LOTE/json/WRPRCProviders.jwt",
      pubEaaProviders: "https://trustedlist.serviceproviders.eudiw.dev/LOTE/json/PubEAAProviders.jwt",
      qeaProviders: nil,
      eaaProviders: [:]
    )

    let classifications: EtsiContextTypeMappings = [
      DocumentTypeIdentifier.mDocPid.rawValue: .pid,
      DocumentTypeIdentifier.sdJwtPid.rawValue: .pid
    ]

    return TrustConfiguration(
      trustSource: .etsi(
        EtsiTrustSource(
          loteLocations: loteLocations,
          loteSignerTrustAnchors: loteSignerTrustAnchors,
          contextTypeMappings: classifications,
          revocationPolicy: .disabled
        )
      ),
      fallbackTrustSource: .staticList(
        StaticListTrustSource(
          rootCertificates: staticRootCertificates,
          revocationPolicy: .ocspOnly
        )
      ),
      defaultPolicy: .warning,
      docTypePolicies: [
        DocumentTypeIdentifier.mDocPid.rawValue: .enforce,
        DocumentTypeIdentifier.sdJwtPid.rawValue: .enforce
      ],
      requireSignedMetadata: true,
      statusTrustPolicy: .warning,
      readerTrustPolicy: .enforce,
      wrprcVpTrustPolicy: .warning,
      wrprcVciTrustPolicy: .enforce
    )
  }

  var staticRootCertificates: [Data] {
    [
      "pidissuerca02_cz",
      "pidissuerca02_ee",
      "pidissuerca02_eu",
      "pidissuerca02_lu",
      "pidissuerca02_nl",
      "pidissuerca02_pt",
      "pidissuerca02_ut",
      "r45_staging"
    ].compactMap { loadCertificate($0) }
  }

  /// The certificates that authenticate the signer of the trusted lists that `trustConfiguration` fetches.
  /// The development lists are signed under `pidissuerca02_eu`; use your scheme operator's list-signing
  /// certificate in production (see GO_LIVE Trust Store).
  var loteSignerTrustAnchors: [Data] {
    ["pidissuerca02_eu"].compactMap { loadCertificate($0) }
  }

  var logFileName: String? {
    Self.logFileName(for: configLogic.appBuildType)
  }

  /// The log file's name for `buildType`: debug builds only.
  static func logFileName(for buildType: AppBuildType) -> String? {
    buildType == .DEBUG ? debugLogFileName : nil
  }

  /// The log file's name in debug builds; a release build deletes a file of this name that an earlier build left.
  static let debugLogFileName = "eudi-ios-wallet-logs"

  var documentsCategories: DocumentCategories {
    [
      .Government: [
        .mDocPid,
        .sdJwtPid,
        .other(formatType: "org.iso.18013.5.1.mDL"),
        .other(formatType: "eu.europa.ec.eudi.pseudonym.age_over_18.1"),
        .other(formatType: "urn:eu.europa.ec.eudi:pseudonym_age_over_18:1"),
        .other(formatType: "eu.europa.ec.eudi.tax.1"),
        .other(formatType: "urn:eu.europa.ec.eudi:tax:1"),
        .other(formatType: "eu.europa.ec.eudi.pseudonym.age_over_18.deferred_endpoint"),
        .other(formatType: "eu.europa.ec.eudi.cor.1")
      ],
      .Travel: [
        .other(formatType: "org.iso.23220.2.photoid.1"),
        .other(formatType: "org.iso.23220.photoID.1"),
        .other(formatType: "org.iso.18013.5.1.reservation")
      ],
      .Finance: [
        .other(formatType: "eu.europa.ec.eudi.iban.1"),
        .other(formatType: "urn:eu.europa.ec.eudi:iban:1")
      ],
      .Education: [],
      .Health: [
        .other(formatType: "eu.europa.ec.eudi.hiid.1"),
        .other(formatType: "urn:eu.europa.ec.eudi:hiid:1"),
        .other(formatType: "eu.europa.ec.eudi.ehic.1"),
        .other(formatType: "urn:eu.europa.ec.eudi:ehic:1"),
        .other(formatType: "urn:eudi:ehic:1")
      ],
      .SocialSecurity: [
        .other(formatType: "eu.europa.ec.eudi.pda1.1"),
        .other(formatType: "urn:eu.europa.ec.eudi:pda1:1")
      ],
      .Retail: [
        .other(formatType: "eu.europa.ec.eudi.loyalty.1"),
        .other(formatType: "eu.europa.ec.eudi.msisdn.1"),
        .other(formatType: "urn:eu.europa.ec.eudi:msisdn:1")
      ],
      .Other: [
        .other(formatType: "eu.europa.ec.eudi.por.1"),
        .other(formatType: "urn:eu.europa.ec.eudi:por:1")
      ]
    ]
  }

  var transactionLogger: any TransactionLogger {
    return self.transactionLoggerImpl
  }

  var revocationIntervalSeconds: TimeInterval {
    300
  }

  var workerStopTimeoutSeconds: TimeInterval {
    30
  }

  var deferredIssuanceConfig: DeferredIssuanceConfig {
    DeferredIssuanceConfig(initialPollingDelaySeconds: 5, failureRetryDelaySeconds: 30)
  }

  var documentIssuanceConfig: DocumentIssuanceConfig {
    return switch configLogic.appBuildVariant {
    case .DEMO:
      DocumentIssuanceConfig(
        defaultCredentialOptions: CredentialOptions(
          credentialPolicy: .rotateUse,
          batchSize: 1,
          reissueTriggerLifetimeLeft: 24 * 60 * 60
        ),
        documentSpecificCredentialOptions: [
          DocumentTypeIdentifier.mDocPid: CredentialOptions(
            credentialPolicy: .oneTimeUse,
            batchSize: 10,
            reissueTriggerUnused: 2
          ),
          DocumentTypeIdentifier.sdJwtPid: CredentialOptions(
            credentialPolicy: .oneTimeUse,
            batchSize: 10,
            reissueTriggerUnused: 2
          )
        ],
        reIssuanceBackgroundRule: ReIssuanceBackgroundRule(
          backgroundIntervalSeconds: 300
        )
      )
    case .DEV:
      DocumentIssuanceConfig(
        defaultCredentialOptions: CredentialOptions(
          credentialPolicy: .rotateUse,
          batchSize: 1,
          reissueTriggerLifetimeLeft: 24 * 60 * 60
        ),
        documentSpecificCredentialOptions: [
          DocumentTypeIdentifier.mDocPid: CredentialOptions(
            credentialPolicy: .oneTimeUse,
            batchSize: 60,
            reissueTriggerUnused: 2
          ),
          DocumentTypeIdentifier.sdJwtPid: CredentialOptions(
            credentialPolicy: .oneTimeUse,
            batchSize: 60,
            reissueTriggerUnused: 2
          )
        ],
        reIssuanceBackgroundRule: ReIssuanceBackgroundRule(
          backgroundIntervalSeconds: 300
        )
      )
    }
  }

  var trustMarkSource: TrustMarkSource {
    .static(
      information: TrustMarkInformation(
        trustMarkResourceURL: "https://gist.githubusercontent.com/sraptis-scy/025334375fe26177d9a7bcb60fd8a93f/raw/TrustMarkResource.json",
        listOfCertifiedWalletsURL: "https://eidas.ec.europa.eu/efda/wallet/certified",
        walletSolutionInfoPageURL: "https://eidas.ec.europa.eu/efda/wallet/certified?id=WALLET_SOLUTION_ID"
      )
    )
  }
}

private extension WalletKitConfigImpl {
  /// The certificate `name`, or `nil` when the app does not hold it or it cannot be read. A debug build prints which
  /// one is missing, as the wallet runs on without it and only its trust checks fail.
  func loadCertificate(_ name: String) -> Data? {
    do {
      guard let url = Bundle.main.url(forResource: name, withExtension: "der") else {
        throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "\(name).der"])
      }
      return try Data(contentsOf: url)
    } catch {
      error.log()
      return nil
    }
  }
}
