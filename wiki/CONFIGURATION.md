# How to configure the application

<a id="general-configuration"></a>

This page describes every setting of the wallet once: what it does, the value it ships with and when
to change it. What a production wallet must set, and how to prove it, is in the
[production go-live guide](GO_LIVE.md). Building, schemes and local services are in
[HOW_TO_BUILD.md](HOW_TO_BUILD.md).

A setting is a property of a configuration type. To change it, edit the implementation in the same
file. The [production reference](#production-reference) lists them all with their files.

Four settings depend on the build variant (`Dev` or `Demo`): `issuersConfig`,
`documentIssuanceConfig`, `walletProviderAttestationUrl` and the signing services in `RQESConfig`.
`logFileName` and `printLogs` depend on the build type (`Debug` or `Release`). Every other setting has
one value for all builds.

The `.xcconfig` files in `Wallet/Config` set the variant and the type. `Wallet/Wallet.plist` passes them to
`ConfigLogic`:

| Value | Read as | Meaning |
| --- | --- | --- |
| `BUILD_VARIANT` | `appBuildVariant` | `DEV` or `DEMO`. A missing value counts as `DEV`. |
| `BUILD_TYPE` | `appBuildType` | `DEBUG` or `RELEASE`. A missing value counts as `RELEASE`. |
| `CHANGELOG_URL` | `changelogUrl` | The page that "Changelog" in Settings opens. Without it the entry is hidden. |

The `EudiReferenceWalletIDProvider` extension has none of these values, so it always uses the `Dev` ones;
[Step 1 of the go-live guide](GO_LIVE.md#step-1-create-the-production-build) shows how to give it its own.

## Table of contents

* [Issuers](#issuers)
* [Wallet Provider attestation](#wallet-provider-attestation)
* [Trust](#trust)
* [Registration certificates](#registration-certificates)
* [Presentation](#presentation)
* [Document keys and issuance](#document-keys-and-issuance)
* [Deferred issuance](#deferred-issuance)
* [Revocation](#revocation)
* [Remote signing (RQES)](#remote-signing-rqes)
* [First document requirement](#first-document-requirement)
* [Digital Credentials API](#digital-credentials-api)
* [Deep link schemes](#deep-link-schemes)
* [PIN storage](#pin-storage)
* [PIN lockout](#pin-lockout)
* [Session lock](#session-lock)
* [Screen protection](#screen-protection)
* [Network](#network)
* [Logging](#logging)
* [Analytics](#analytics)
* [Trust Mark](#trust-mark)
* [Theme](#theme)
* [Production reference](#production-reference)

## Issuers

`WalletKitConfig.issuersConfig` in `Modules/logic-core/Sources/Config/WalletKitConfig.swift` lists the
issuers the wallet can use, as `VciConfig` entries. The `Dev` and `Demo` builds have two issuers each.

One entry:

```swift
VciConfig(
  config: .init(
    credentialIssuerURL: "https://issuer.example.com",
    clientId: "your-client-id",
    keyAttestationsConfig: .init(
      walletAttestationsProvider: walletKitAttestationProvider,
      popKeyOptions: KeyOptions(
        secureAreaName: SecureEnclaveSecureArea.name,
        accessControl: .empty
      )
    ),
    authFlowRedirectionURI: URL(string: "com.example.wallet://authorization")!,
    parUsage: .required(authorizationCodeDPoPBinding: true),
    allowPlainJwtProof: false,
    requireDpop: true,
    issuerMetadataPolicy: trustConfiguration.issuerMetadataPolicy,
    validateRegistrationCertificate: validateIssuerRegistrationCertificate,
    encryptionSupportConfig: .init(credentialResponseEncryptionPolicy: .supported)
  ),
  order: 0,
  logoOrigins: ["https://static.example.com"]
)
```

The wallet keys the entries by the host of `credentialIssuerURL`, so two entries must not share a host.

`VciConfig` has three members:

| Member | Shipped value | Meaning |
| --- | --- | --- |
| `config` | See below | The OpenID4VCI settings of the issuer. |
| `order` | `0` and `1` | Position in the list on "Add document"; the higher number comes first. |
| `logoOrigins` | Empty, or `https://eudiw.dev` | Origins, besides the issuer's own, that may serve the issuer's logo. |

`config` is WalletKit's `OpenId4VciConfiguration`:

| Parameter | Shipped value | Meaning |
| --- | --- | --- |
| `credentialIssuerURL` | Test issuers | The issuer's identifier. A credential offer must name it exactly. |
| `clientId` | `eudiw-abca` | The wallet's client identifier at the issuer. |
| `keyAttestationsConfig` | Wallet Provider, Secure Enclave | Supplies the wallet and key attestations. |
| `authFlowRedirectionURI` | `eu.europa.ec.euidi://authorization` | Where the issuer returns after sign-in. |
| `parUsage` | `.required(authorizationCodeDPoPBinding: true)` | Pushed Authorization Requests, bound to the DPoP key. |
| `allowPlainJwtProof` | `false` | Whether a proof without key attestation may be sent. |
| `requireDpop` | `true` | Whether access tokens must be bound with DPoP. |
| `dpopKeyOptions` | Not set | Where the DPoP key is kept. |
| `issuerMetadataPolicy` | `trustConfiguration.issuerMetadataPolicy` | Whether issuer metadata must be signed. |
| `validateRegistrationCertificate` | `validateIssuerRegistrationCertificate` | See [Registration certificates](#registration-certificates). |
| `encryptionSupportConfig` | `.supported` | Encryption of the credential request and response. |
| `authResponseIssChecking` | Not set (`.never`) | Whether the `iss` authorization response parameter is checked. |
| `rejectMissingMandatoryClaims` | Not set (`false`) | Whether a credential without a mandatory claim is refused. |
| `userAuthenticationRequired` | Not set (`false`) | Whether the device's own authentication is asked for before a document is issued. |
| `authorizationFlowHandler` | Not set | How the issuer's sign-in is shown. |

Keep `popKeyOptions`, `issuerMetadataPolicy` and `validateRegistrationCertificate` in every entry you
add. Without them WalletKit uses its own defaults: a software key in the Keychain for the client
attestation, unsigned metadata accepted, and no registration check.

* **`issuerMetadataPolicy`.** The shipped value requires metadata signed by a party on the access
  certificate list (`wrpacProviders`), because `TrustConfiguration.requireSignedMetadata` is `true`. Its
  `sub` must name the issuer.
* **`allowPlainJwtProof`.** With `false`, only attested proofs are sent. Set it to `true` only for an
  issuer that supports no key attestation. The proof key is then not attested.
* **`dpopKeyOptions`.** Unset, the DPoP key is a software key in the Keychain. To keep it in the Secure
  Enclave, pass `KeyOptions(secureAreaName: SecureEnclaveSecureArea.name, accessControl: .empty)`.
* **`encryptionSupportConfig`.** With `.supported`, the wallet encrypts when the issuer's metadata
  offers encryption and otherwise relies on TLS alone. `.required` refuses an issuer without it.
  `ecConfig`, `rsaConfig` and `supportedEncryptionMethods` restrict the key types and methods.
* **`authResponseIssChecking`.** `.ifSupported` checks `iss` (RFC 9207) when the authorization server
  announces it. `.required` also refuses a server that does not.
* **`rejectMissingMandatoryClaims`.** With `true`, a credential that lacks a claim the metadata marks
  `mandatory` is not stored and its issuance fails. With `false`, it is stored as it is.
* **`authorizationFlowHandler`.** Unset, WalletKit shows the sign-in in an `ASWebAuthenticationSession`
  sheet. A custom `AuthorizationFlowHandler` must return the full URL the issuer redirected to, unchanged:
  WalletKit reads `code`, `state` and `iss` from it and checks `state`. If the issuer asks for a
  presentation during issuance, return the URL of that request. It needs a registered scheme other than the
  one in `authFlowRedirectionURI`. With the system browser, the app must receive the redirect itself,
  through a registered scheme or universal link, and pass it to the handler; the wallet's deep-link code
  does not do this. When the wallet cancels an issuance, the handler must close its browser and throw
  `CancellationError`.

### Documents an issuer offers

The list on "Add document" comes from the issuer's metadata. To add, remove or rename a document, change
the metadata; the wallet needs no change.

`WalletKitConfig.documentsCategories` sorts documents into the groups of the "Documents" tab
(`Government`, `Travel`, `Finance`, `Education`, `Health`, `SocialSecurity`, `Retail`, `Other`). It maps
doc types and `vct` values to a `DocumentCategory`. A type you do not list appears under `Other`. Add the
types your issuers use.

### Credential offers

An offer is accepted only from an issuer in `issuersConfig`:

* An offer inside the link must name a configured issuer as its `credential_issuer`, written exactly as
  its `credentialIssuerURL`.
* An offer passed by address must be served over `https` from a configured issuer's origin, and must name
  a configured issuer too.

Any other offer ends with "This offer comes from an issuer that this wallet is not set up to use". To
accept an issuer's offers, add an entry for it.

### Issuer logos and other remote images

Every remote image loads over `https` only (`RemoteImagePolicy`). A redirect must stay on the image's
origin, and a download stops above 2 MiB (`RemoteImagePolicy.maxImageByteCount`). An issuer's logo must
also come from the issuer's origin or one of its `logoOrigins`. Otherwise the placeholder icon shows.

An image inside a credential, such as a portrait, is not decoded above 40 megapixels and is scaled down
to 2048 pixels a side (`ImageDecodeLimits`).

## Wallet Provider attestation

`WalletProviderAttestationConfig.walletProviderAttestationUrl` in
`Modules/logic-core/Sources/Config/WalletProviderAttestationConfig.swift` is the base URL of the service
that attests the wallet and its keys. The shipped values are the test services.

```swift
var walletProviderAttestationUrl: String {
  switch configLogic.appBuildVariant {
  case .DEMO:
    "https://wallet-provider.eudiw.dev"
  case .DEV:
    "https://dev.wallet-provider.eudiw.dev"
  }
}
```

`WalletKitAttestationProviderImpl` sends two requests to it:

| Path | Body | Result |
| --- | --- | --- |
| `wallet-instance-attestation/jwk` | `{"jwk": …}` | Wallet instance attestation |
| `key-attestation/jwk-set` | `{"jwkSet": {"keys": […]}, "nonce": …}` | Key attestation |

The bodies hold public keys only and prove nothing about the app that sends them. Replace this class to
send App Attest or DeviceCheck evidence; see
[Wallet Provider Attestation](GO_LIVE.md#wallet-provider-attestation).

## Trust

`WalletKitConfig.trustConfiguration` decides which certificates the wallet trusts and what happens when
one is not trusted. `WalletKitController` passes it to `EudiWallet`. The value is the same in every build.

```swift
var trustConfiguration: TrustConfiguration {
  let loteLocations = SupportedLists<NSString>(
    pidProviders: "https://trust.example.com/PIDProviders.jwt",
    walletProviders: nil,
    wrpacProviders: "https://trust.example.com/WRPACProviders.jwt",
    wrprcProviders: "https://trust.example.com/WRPRCProviders.jwt",
    pubEaaProviders: "https://trust.example.com/PubEAAProviders.jwt",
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
        revocationPolicy: .ocspOnly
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
```

The sample differs from the shipped code in the list addresses and in the first `revocationPolicy`, which
ships as `.disabled` for the test lists.

### Trust sources

The primary source is a set of signed ETSI trusted lists (LoTE), loaded at run time. The fallback is a
list of root certificates in the app.

| Setting | Shipped value | Meaning |
| --- | --- | --- |
| `loteLocations` | Test lists | Address of each list. A `nil` list gives no trust for its purpose. |
| `loteSignerTrustAnchors` | `pidissuerca02_eu` | Certificates that may sign the lists, or that issue their signers. |
| `contextTypeMappings` | PID in both formats | Which list validates which document type. |
| `cacheTtlHours` | Not set (24) | How long a loaded list is used. |
| `revocationPolicy` | `.disabled` (lists), `.ocspOnly` (fallback) | How certificate revocation is checked. |
| `staticRootCertificates` | Eight test certificates | The fallback anchors. |

A list whose signer is not one of `loteSignerTrustAnchors`, and does not chain to one, is rejected. With
no anchors, or with one that is not a DER certificate, every list is rejected. The signer's own revocation is not
checked. A `customJwtSignatureVerifier` on `EtsiTrustSource` replaces this check; none is set.

The fallback covers issued documents and their status lists only. Verifiers, signed issuer metadata and
registration certificates are checked against the lists alone.

`revocationPolicy` is a `PkixRevocationPolicy`: `.disabled`, `.ocspOnly`, `.ocspPriority`, `.crlOnly` or
`.crlPriority`. Every value except `.disabled` needs a positive answer for each certificate below the
trusted entry, so an unreachable service counts as a failure. The values that use CRLs also need a
`crlChecker`.

The certificates are DER files in `Wallet/Certificate`. The names in `staticRootCertificates` and
`loteSignerTrustAnchors` must match the file names without `.der`, and each file must be in the app
target's Copy Bundle Resources phase. A name without a file is skipped without an error:

```swift
var staticRootCertificates: [Data] {
  ["your_root_ca"].compactMap { loadCertificate($0) }
}

var loteSignerTrustAnchors: [Data] {
  ["your_list_signing_ca"].compactMap { loadCertificate($0) }
}
```

### Trust policies

`.enforce` stops the flow when a certificate is not trusted. `.warning` lets it go on and only reports
or logs the result.

| Setting | Shipped value | Applies to |
| --- | --- | --- |
| `docTypePolicies` | PID: `.enforce` | The signer of an issued document of the listed types. |
| `defaultPolicy` | `.warning` | The signer of every other issued document. |
| `requireSignedMetadata` | `true` | Whether an issuer must sign its metadata. |
| `statusTrustPolicy` | `.warning` | The signer of a document's status list. |
| `readerTrustPolicy` | `.enforce` | The access certificate of a verifier or reader. |
| `wrprcVpTrustPolicy` | `.warning` | The registration certificate of a verifier. |
| `wrprcVciTrustPolicy` | `.enforce` | The registration certificate of an issuer. |
| `sdJwtMetadataKeyIssuers` | Not set (empty) | Issuers that sign an SD-JWT with a key from their own metadata. |

* **Document signer.** Under `.enforce` a document with an untrusted signer is not stored and the
  issuance ends with "Issuance blocked". A type that no list or fallback anchor covers cannot be
  validated, so it is refused too. Map every type in `contextTypeMappings` before you enforce it.
* **`sdJwtMetadataKeyIssuers`.** Maps a `vct` to the issuer URLs that may sign without an `x5c` chain. No
  trusted list can check such a key. An unlisted issuer that sends no chain is refused under `.enforce`.
* **`readerTrustPolicy`.** Under `.enforce` a signed request with an untrusted certificate is refused,
  online and over Bluetooth. A proximity reader that sends no authentication is not refused by either
  value: the consent screen warns, and Share waits until the user accepts the warning.

## Registration certificates

An access certificate (WRPAC) says who a party is. A registration certificate (WRPRC) says what it is
registered to do: its identity, purpose, privacy policy, and the documents and claims it may issue or ask
for. The two are checked against separate lists, `wrpacProviders` and `wrprcProviders`.

`WalletKitConfig.validateIssuerRegistrationCertificate` turns the check on, for issuers and verifiers. It
reads the "Check Registration Certificates" switch in Settings, which is off by default. A change applies
after the app restarts. To fix the value in code:

```swift
var validateIssuerRegistrationCertificate: Bool {
  true
}
```

Then remove the switch, or it does nothing: the item titled `.validateIssuerRegistration` in
`SettingsViewModel.buildUi()`.

While the check is off, no registration is read or shown, and nothing is refused because of one.

While it is on:

| Flow | Result of a failed check |
| --- | --- |
| Issuance | "Issuance blocked", before anything is issued. Nothing is stored. |
| Online presentation | The request shows without the verified badge. Share waits for the user's acknowledgement. |
| Proximity presentation | The same as online. A reader without a registration certificate gets no warning. |

* An issuer that publishes no registration (`issuer_info`) fails every issuance.
* The app refuses an issuance on any registration warning, whatever `wrprcVciTrustPolicy` says. That
  includes a status list that cannot be reached.
* `wrprcVpTrustPolicy: .warning` brings a failed verifier check to the consent screen. `.enforce` ends the
  request instead.
* Claims outside the verifier's registered scope are marked on the consent screen.

## Presentation

### OpenID4VP

`WalletKitConfig.vpConfig` holds the settings for online presentation:

```swift
var vpConfig: OpenId4VpConfiguration {
  .init(
    clientIdSchemes: [.x509SanDns, .x509Hash],
    supportedTransactionDataTypes: supportedTransactionDataTypes,
    validateRegistrationCertificate: validateIssuerRegistrationCertificate
  )
}
```

| Parameter | Shipped value | Meaning |
| --- | --- | --- |
| `clientIdSchemes` | `.x509SanDns`, `.x509Hash` | How a verifier may identify itself. |
| `supportedTransactionDataTypes` | See below | Transaction data the wallet accepts. |
| `validateRegistrationCertificate` | The registration setting | See [Registration certificates](#registration-certificates). |
| `errorDispatchPolicy` | Not set (`.allClients`) | Which verifiers get an error response. |

Pass the last two shipped parameters even if you change the first. WalletKit's defaults are an empty list
of transaction data types, which refuses every request that carries one, and a registration check that is
always on.

List only schemes that authenticate the verifier. `.redirectUri` does not.

`errorDispatchPolicy` decides who receives an OpenID4VP error. `.allClients` sends it to the response
address of any request. `.onlyAuthenticatedClients` sends nothing to a verifier that was not
authenticated.

A request object fetched through `request_uri` must be signed with ES256. With `request_uri_method=post`, it
must also be encrypted to the key the wallet sends.

To accept a verifier that has no suitable certificate, register it in the app. This needs
`import OpenID4VP`:

```swift
clientIdSchemes: [
  .x509SanDns,
  .x509Hash,
  .preregistered(
    [
      PreregisteredClient(
        clientId: "your-verifier-id",
        verifierLegalName: "Your Verifier",
        webKeys: verifierKeys,
        jarSigningAlg: JWSAlgorithm(.ES256)
      )
    ]
  )
]
```

`verifierKeys` is a `WebKeySet`, which can be created from a JWKS string. `jarSigningAlg` defaults to
RS256, which does not work with `request_uri`.

### Transaction data

`WalletKitConfig.supportedTransactionDataTypes` lists the `transaction_data` types the wallet accepts. It
ships with `.qesApprovalRequest` and `.qesRequest`, for approving remote signatures. The request screen
shows their content under "Data to be signed". A request with any other type is refused, and one whose
transaction data the wallet cannot show in full is declined. Add a type only when the request screen can show
everything the user approves with it.

### Pictures of the holder

`ConfigUiLogic.userImageClaimKeys` in `Modules/logic-ui/Sources/Config/ConfigUiLogic.swift` names the
claims that hold a picture of the user, by the last element of their path. It ships with `portrait` and
`picture`. A request for one shows a biometric-data notice, and sharing it asks for a confirmation. Add
the claims your credentials use.

## Document keys and issuance

### Access to stored documents

`WalletKitConfig.userAuthenticationRequired` makes WalletKit ask for the device's own authentication before
the app sends a document. It ships as `false`: the wallet's PIN or biometrics protect the documents. It
does not cover issuance, which has its own `userAuthenticationRequired` in each issuer's `config`. It does
not cover the extension, which asks for the wallet's PIN or biometrics.

`WalletKitControllerImpl` passes these values to WalletKit when it creates the wallet:

| Value | Shipped value | Meaning |
| --- | --- | --- |
| `serviceName`, `accessGroup` | From `ConfigLogic.keyChainConfig` | Where WalletKit keeps the documents in the Keychain. The app and the extension must use the same values, and an update must not change them. |
| `deviceAuthMethod` | `.deviceSignature` | How an mdoc proves its key in a proximity presentation. |
| `uiCulture` | The device's language | The language of names that issuers publish. |

### Key options

`WalletKitConfig.keyOptions` sets how the key of every issued document is created and used. It applies to
first issuance, offers, re-issue and deferred issuance.

```swift
var keyOptions: KeyOptions? {
  KeyOptions(
    curve: .P256,
    secureAreaName: SecureEnclaveSecureArea.name,
    accessControl: .requireUserPresence
  )
}
```

The shipped value has `accessControl: .empty`.

| Field | Shipped value | Meaning |
| --- | --- | --- |
| `curve` | `.P256` | The only curve the Secure Enclave supports. |
| `secureAreaName` | `SecureEnclaveSecureArea.name` | Where keys live. `SoftwareSecureArea.name` is the alternative. |
| `accessProtection` | Not set | When the key can be used. Unset is `.whenPasscodeSetThisDeviceOnly`. |
| `accessControl` | `.empty` | What the user must do each time the key is used. |
| `keyPurposes` | Not set (all) | It has no effect: the secure areas do not read it. |

* Use the constants for `secureAreaName`. An unknown name silently selects the default secure area.
* `accessControl` can be `.empty` (nothing), `.requireUserPresence` (biometrics or passcode),
  `.requireBiometryAny`, `.requireBiometryCurrentSet` (a new enrolment makes the key unusable) or
  `.custom(_:)`. Unset, it means `.requireUserPresence`.
* With `.whenPasscodeSetThisDeviceOnly`, keys can be created only on a device with a passcode, and
  removing the passcode deletes them. Keep a value that ends in `ThisDeviceOnly`, so that keys never
  leave the device in a backup.

One value applies to all documents. To use stricter keys for some types, add type-specific options beside
`documentIssuanceConfig`. Use them in every place where `WalletKitController` passes
`walletKitConfig.keyOptions`: offers, first issuance, re-issue, deferred issuance and resumed issuance. A
place you miss creates keys with the general options.

### Batches and re-issue

`WalletKitConfig.documentIssuanceConfig` sets how many copies of a document are issued and how they are
used:

```swift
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
```

| Setting | Shipped value | Meaning |
| --- | --- | --- |
| `credentialPolicy` | PID `.oneTimeUse`, others `.rotateUse` | One-time copies cannot be linked across verifiers. Rotated copies are reused. |
| `batchSize` | PID 10 (`Demo`) or 60 (`Dev`), others 1 | Copies per issuance. The issuer's own limit applies as well. |
| `reissueTriggerUnused` | PID 2 | One-time copies: re-issue when this many unused ones are left, or fewer. An expired document is re-issued however many are left. |
| `reissueTriggerLifetimeLeft` | 24 hours, for all but the PID | Rotated copies: re-issue when this many seconds of validity are left, or fewer. It must be shorter than the validity that the issuer gives, or the document is due again after every re-issue. |
| `backgroundIntervalSeconds` | 300 | How often the wallet looks for documents to re-issue. |

If neither the document nor this configuration sets a trigger, the wallet uses 2 unused copies and 24 hours.

The check runs while the app is in front, first 30 seconds after login. A revoked or suspended document is
not re-issued. Without a connection nothing is re-issued, and a later check tries again. With one-time use,
choose a batch size and a trigger that outlast a period without network.

A document keeps the policy, the batch size and any trigger it was issued with, also when it is re-issued.
A changed value applies to documents issued later.

"Add document" issues all PID formats together with one set of options, so give `mDocPid` and `sdJwtPid` the
same values.

The "Documents" tab and the details of a document show how many of its copies are left. The "Batch issuance
counter" switch in Settings hides the number; it is on by default.

## Deferred issuance

Some issuers accept a request and deliver the document later. The wallet keeps asking until it arrives.
`WalletKitConfig.deferredIssuanceConfig` sets the waiting times:

```swift
var deferredIssuanceConfig: DeferredIssuanceConfig {
  DeferredIssuanceConfig(
    initialPollingDelaySeconds: 5,
    failureRetryDelaySeconds: 30
  )
}
```

| Setting | Shipped value | Meaning |
| --- | --- | --- |
| `initialPollingDelaySeconds` | 5 | The wait when the issuer sends no interval. |
| `failureRetryDelaySeconds` | 30 | The shortest wait after a failed request. |

Both must be above 0, or the app crashes. The issuer's own `interval` is used when it sends one.
After a failure the wallet waits the longer of the setting, the issuer's last interval and a `Retry-After`
header (at most a day).

The wallet asks only while it is unlocked and in front. It never gives up or deletes a pending document on
its own. When the issuer reports the transaction as invalid, or its certificate is not trusted, the
document shows "Issuance failed" until the user deletes it.

## Revocation

| Setting in `WalletKitConfig` | Shipped value | Meaning |
| --- | --- | --- |
| `revocationIntervalSeconds` | 300 | How often the status of each document is checked. |
| `workerStopTimeoutSeconds` | 30 | How long a wallet reset waits for a running check to finish. |

The check runs while the app is in front, first 30 seconds after login. A revoked or suspended document
is marked and cannot be presented. When a status cannot be refreshed, the last known state stays and the
document's details say so. If a check is still running after `workerStopTimeoutSeconds`, the reset stops
with an error and deletes nothing.

`TrustConfiguration.statusTrustPolicy` decides whether the signer of a status list must be trusted; see
[Trust](#trust).

## Remote signing (RQES)

`RQESConfig` in `Modules/logic-business/Sources/Config/RQESConfig.swift` configures the signing SDK. It
implements the SDK's `EudiRQESUiConfig`.

| Member | Shipped value | Meaning |
| --- | --- | --- |
| `rssps` | One test service per variant | The signing services the user can choose. |
| `printLogs` | `true` in debug builds only | Whether the SDK prints to the console. |
| `transactionLogger` | The wallet's logger | Records each signature in the transaction history. |
| `translations` | Not set (English) | Texts of the SDK's screens. |
| `theme` | Not set | Look of the SDK's screens; see [THEMING.md](THEMING.md). |

One signing service:

```swift
QTSPData(
  name: "Your QTSP",
  rsspId: "https://signing.example.com/csc/v2",
  tsaUrl: "https://timestamp.example.com",
  clientId: "your-client-id",
  clientSecret: "",
  authFlowRedirectionURI: "rqes://oauth/callback",
  hashAlgorithm: .SHA256,
  includeRevocationInfo: false
)
```

* `clientSecret` is a required `String`. Anything written there can be read from the app, so a production
  client must not depend on it; see [RQES Configuration](GO_LIVE.md#rqes-configuration).
* `authFlowRedirectionURI` must use a scheme that is in `CFBundleURLTypes` of `Wallet.plist` and contains
  `rqes`. A link is accepted only when its scheme, host and path match one configured here.
* `tsaUrl` is the timestamp service, and `includeRevocationInfo` asks for revocation data in the signature.
  Both have no effect at present: the SDK signs at level B-B, which holds neither.

## First document requirement

`ConfigLogic.forcePidActivation` in `Modules/logic-business/Sources/Config/ConfigLogic.swift` decides
whether the wallet can be used without a PID. It ships as `false`: after PIN creation the user goes to the
home screen. With `true`, the user must add a PID first.

## Digital Credentials API

On iOS 26 and later, apps and websites can ask the wallet for a document through the system. The
`EudiReferenceWalletIDProvider` extension answers. It runs in its own process and shares the Keychain and
the App Group with the app.

The user controls it with "Allow document requests from apps and websites (DC API)" in Settings
(`Prefs.Key.offerDocumentsToApps`, on by default). While it is off, no document is registered with iOS.

<a id="step-by-step-setup"></a>

### Setup

1. **Identifiers.** The extension's bundle identifier must be the app's plus one component, for example
   `com.example.wallet.IDProvider`. At run time the extension drops the last component to find the App
   Group (`group.<app identifier>`) and the document storage.
2. **Shared group.** Set `SHARED_APP_GROUP_IDENTIFIER` in the extension target's build settings to the
   app's `PRODUCT_BUNDLE_IDENTIFIER`, in every configuration. `Dev` uses `eu.europa.ec.euidi.dev`, `Demo`
   uses `eu.europa.ec.euidi`.
3. **Entitlements.** Both targets need the same Keychain group and App Group. They are written with
   different settings that must give the same value:

   | Entitlement | `EudiWallet.entitlements` | `EudiReferenceWalletIDProvider.entitlements` |
   | --- | --- | --- |
   | `keychain-access-groups` | `$(AppIdentifierPrefix)$(PRODUCT_BUNDLE_IDENTIFIER)` | `$(AppIdentifierPrefix)$(SHARED_APP_GROUP_IDENTIFIER)` |
   | `com.apple.security.application-groups` | `group.$(PRODUCT_BUNDLE_IDENTIFIER)` | `group.$(SHARED_APP_GROUP_IDENTIFIER)` |

4. **Document types.** List the mdoc types you offer under
   `com.apple.developer.identity-document-services.document-provider.mobile-document-types`, in both
   entitlements files. iOS asks the wallet only for these types.
5. **Capability.** Enable "Digital Credentials API – Mobile Document Provider" for both App IDs in the
   Apple Developer account, then create the development and distribution profiles again.

### What is offered

The wallet registers its mdoc documents with iOS after each change to its documents, after a revocation
check changes a document's state, when the switch changes, and when iOS asks for it. A revoked or suspended
document is not registered.

SD-JWT documents are not offered. The extension declares only an `ISO18013MobileDocumentRequestScene`,
which cannot answer an SD-JWT request, so the entitlements hold no
`com.apple.developer.identity-document-services.document-provider.verifiable-credential-types`. To offer
them (iOS 27.3 and later), add an `OpenID4VPRawRequestScene` to `DocumentProviderExtension`, the Verifiable
Credential Provider capability for both App IDs, and then the entitlement. Do not add the entitlement
alone: iOS would offer documents that the extension cannot present.

### Check the setup

* Both targets sign, and their profiles hold the same document types.
* A website request shows the wallet for each declared type that the wallet holds.
* The extension asks for the PIN or biometrics before it shows a request, and again on "Accept".
* The request shows a warning that the requester could not be verified, and "Accept" waits until the user
  accepts it. The extension cannot verify a requester; see
  [Digital Credentials API](GO_LIVE.md#digital-credentials-api).
* With the wallet closed, turn "Allow on Websites" off and on in iOS Settings. A request still finds the
  document.
* With the wallet's own switch off, no document is offered.

## Deep link schemes

The app's URL schemes are in `Wallet/Wallet.plist`, under `CFBundleURLTypes`:

| Scheme | Opens |
| --- | --- |
| `eudi-openid4vp`, `mdoc-openid4vp`, `openid4vp`, `haip-vp`, `eu-eaap` | A presentation request |
| `openid-credential-offer`, `haip-vci` | A credential offer |
| `rqes` | The return from a signing service |

Keep `eu-eaap`. ETSI TS 119 472-2 requires it for a wallet's OpenID4VP authorization endpoint.

To add a scheme, for example `custom-my-offer` for credential offers:

1. Add it to an entry of `CFBundleURLTypes`.

   ```xml
   <string>custom-my-offer</string>
   ```

2. Add a case to `DeepLink.Action` in `Modules/logic-ui/Sources/Model/DeepLink.swift`. A case matches the
   schemes that contain its name, with `_` written as `-`.

   ```swift
   case custom_my_offer
   ```

3. In `DeepLink.Action.parseType(with:and:)`, add it to the pattern of the flow it belongs to.

   ```swift
   case _ where credential_offer.getSchemas(with: urlSchemaController).contains(scheme),
     _ where haip_vci.getSchemas(with: urlSchemaController).contains(scheme),
     _ where custom_my_offer.getSchemas(with: urlSchemaController).contains(scheme):
     return .credential_offer
   ```

4. In `DeepLinkControllerImpl.handleDeepLinkAction` in
   `Modules/logic-ui/Sources/Controller/DeepLinkController.swift`, add it to the matching branch.

   ```swift
   case .credential_offer, .haip_vci, .custom_my_offer:
   ```

A link with an `rqes` scheme opens only when its scheme, host and path match an `authFlowRedirectionURI` in
`RQESConfig`. Change both together. The wallet hands the link's `code` and `state` to the signing SDK, which
ignores an answer it does not wait for. A link that lacks one of them is not handed over.

A link that arrives while the wallet is locked opens after login. A presentation or credential-offer link that
arrives while the signing SDK's screen covers the dashboard opens when that screen closes.

## PIN storage

The PIN is stored in the Keychain as a salted PBKDF2 hash, by `KeychainPinStorageProvider`. To store it
elsewhere, implement `PinStorageProvider`. The protocol is internal, so the class must live in
`logic-authentication`:

```swift
final class CustomPinStorageProvider: PinStorageProvider {

  func hasPin() throws -> Bool {
    // Throw when the record cannot be read. Return false only when there is no complete record.
  }

  func setPin(with pin: String) throws {
    // Store the whole record, or keep the previous one and throw.
  }

  func isPinValid(with pin: String) -> Bool {
    // Compare in constant time.
  }
}
```

Then replace the registration in `LogicAuthAssembly`:

```swift
container.register(PinStorageProvider.self) { _ in
  CustomPinStorageProvider()
}
.inObjectScope(ObjectScope.graph)
```

* `hasPin()` must not return `false` on an error. The wallet offers PIN creation when there is no PIN and
  no stored document, so a wrong `false` can lead a user past the login.
* The app and the extension must be able to read the same record.
* The wallet reset must delete it. `WalletResetControllerImpl` clears only the app's Keychain group and
  its own stores.
* If you also replace WalletKit's document storage, replace the check in
  `WalletKitController.hasStoredDocuments()`. It reads WalletKit's Keychain items.

Which PINs are accepted is set in `AuthenticationConfig`, in
`Modules/logic-authentication/Sources/Config/AuthenticationConfig.swift`:

| Setting | Shipped value | Meaning |
| --- | --- | --- |
| `commonPins` | Ten common PINs | PINs that are refused, besides one repeated digit and runs such as 123456. |
| `requireDeviceSecure` | `false` | Whether the wallet can be used only on a device with a passcode. |

With `requireDeviceSecure` set to `false`, a device without a passcode shows a warning at setup and login.
With `true`, no PIN and no biometrics are accepted until a passcode is set.

## PIN lockout

Repeated wrong PINs lock PIN entry for a growing time. The settings are in `AuthenticationConfig`:

| Setting | Shipped value | Meaning |
| --- | --- | --- |
| `maxFailedPinAttempts` | 3 | Wrong PINs in a row before a lockout. |
| `pinLockoutDurations` | 30, 90, 300 | Seconds of each lockout. The last value repeats. |

The policy applies wherever the wallet asks for the PIN, the extension included. The app and the extension
share one count.

* The lockout survives closing or updating the app. A restart of the device starts it again in full.
  Changing the date does not shorten it.
* The right PIN or a successful biometric check clears the count and the lockout level.
* When an attempt cannot be recorded, the PIN is not checked and an error shows.
* A lockout state that cannot be read counts as the longest lockout.

To keep the state elsewhere, implement `PinThrottleProvider` in `logic-authentication` and register it in
`LogicAuthAssembly` in place of `KeychainPinThrottleProvider`:

* `recordAttempt()` runs before the PIN is checked. It must store the attempt before it returns and throw
  when it cannot. On the last allowed attempt it starts the lockout and returns `.active`.
* `recordSuccess()` clears the count, the level and the lockout.
* `getState()` must return `.active` when the state cannot be read.
* The app and the extension must share the store, and the wallet reset must clear it.

## Session lock

The wallet locks itself, and the user logs in again. The times are in `AuthenticationConfig`:

| Setting | Shipped value | The wallet locks after |
| --- | --- | --- |
| `backgroundLockTimeout` | 60 | This many seconds in the background. |
| `idleLockTimeout` | 300 | This many seconds without a touch, text input or VoiceOver focus change. |
| `protectedFlowLockTimeout` | 600 | This many seconds in the background, or behind another screen, during an issuance, presentation, signature or reset. |

A lock closes whatever is on screen and stops a running presentation. After login the user starts from the
home screen.

`ConfigUiLogic` holds the lists the lock works with. Extend them when you add screens:

| Setting | Holds |
| --- | --- |
| `protectedFlowRouteKeys` | Screens that use `protectedFlowLockTimeout`. Add a screen that sends the user to a website and back. |
| `loginRouteKeys` | Screens a locked wallet may show. Add a screen shown before login. |
| `coveringScreenModules` | Modules of SDKs that present their own screens over the wallet; `EudiRQESUi` ships. Add yours. |

Present such an SDK's screens as `.fullScreen`. The dashboard then opens a link that arrived under them as soon as
it is visible again. Under any other style it is not told that they have closed.

The idle time pauses while such an SDK's screen or the issuer's sign-in covers the wallet, because the
wallet cannot see touches there. `protectedFlowLockTimeout` limits the pause.

The proximity QR screen is not a protected screen. Leaving the app there stops the Bluetooth session at
once.

## Screen protection

`ConfigUiLogic.hideContentWhileCaptured` hides the wallet while its screen is recorded, mirrored or
shared. It ships as `false`, so that screens can be recorded during development.

With `true`:

* A cover hides every screen, sheet and alert of the app and the extension during a capture. The wallet
  cannot be used until the capture ends.
* The cover also shows in the app switcher and while a system prompt is in front.

iOS does not let an app block a screenshot. With `false`, the app only blurs its own screens in the app
switcher; the blur does not cover sheets, alerts, SDK screens or the extension.

The wallet does not allow third-party keyboards (`AppDelegate`).

## Network

`NetworkConfig` in `Modules/logic-api/Sources/Config/NetworkConfig.swift` sets the time limits of the
app's HTTP session. WalletKit uses the same session, except for status lists.

| Setting | Shipped value | Meaning |
| --- | --- | --- |
| `requestTimeout` | 30 | Seconds a request may wait without receiving data. |
| `resourceTimeout` | 60 | Seconds a request may take in all. |

The session keeps no cookies and no cache. Certificate pinning is not configured. To add it, create the
`URLSession` in `NetworkSessionProviderImpl` with your own delegate. The trusted lists, the signing SDK,
remote images and the issuer's sign-in do not use this session. For status lists WalletKit copies the
session's settings but not your delegate. To pin them too, pass your own `statusNetworking` to `EudiWallet`
in `WalletKitController`.

For self-signed certificates in development, see
[How to work with self-signed certificates](HOW_TO_BUILD.md#how-to-work-with-self-signed-certificates-on-ios).

## Logging

`WalletKitConfig.logFileName` names the file WalletKit writes its log to. It is set in debug builds and
`nil` in release builds. The file holds authorization request URLs, transaction identifiers, session
transcripts and nonces. When there is a log, Settings shows "Retrieve logs", which shares the file.

`WalletKitConfig.transactionLogger` records presentations, issuances and signatures in the transaction
history. Keep it: users need the history to exercise their rights.

`RQESConfig.printLogs` prints the errors of the signing service to the console in debug builds. They can
contain a token.

## Analytics

No analytics provider is included. To add one, create both types in `logic-analytics`, whose protocols are
internal:

```swift
struct MyAnalyticsProvider: AnalyticsProvider {

  func initialize(key: String) {
    // Start your analytics SDK.
  }

  func logScreen(screen: String, arguments: [String: String]) {
    logEvent(event: screen, arguments: arguments)
  }

  func logEvent(event: String, arguments: [String: String]) {
    // Send the event.
  }
}

@objc(AnalyticsConfigImpl)
final class AnalyticsConfigImpl: NSObject, AnalyticsConfig {
  var analyticsProviders: [String: AnalyticsProvider] {
    ["YOUR_KEY": MyAnalyticsProvider()]
  }
}
```

`LogicAnalyticsAssembly` finds the class by its Objective-C name, so keep the `@objc(AnalyticsConfigImpl)`
attribute and the `NSObject` superclass. Without them analytics is silently off.

The provider receives the key of each screen the user opens and fixed facts about it. When you add a
screen, do not put a document, a name, an identifier or a link into `AppRouteModule.info` or
`UIConfigType.log`.

## Trust Mark

`WalletKitConfig.trustMarkSource` supplies the EUDI Wallet Trust Mark. The wallet shows it when it is first
opened and in "About EUDI Wallet".

```swift
var trustMarkSource: TrustMarkSource {
  .static(
    information: TrustMarkInformation(
      trustMarkResourceURL: "https://wallet.example.com/TrustMarkResource.json",
      listOfCertifiedWalletsURL: "https://eidas.ec.europa.eu/efda/wallet/certified",
      walletSolutionInfoPageURL: "https://eidas.ec.europa.eu/efda/wallet/certified?id=your-id"
    )
  )
}
```

| Parameter | Shipped value | Used for |
| --- | --- | --- |
| `trustMarkResourceURL` | A sample file | JSON with the Trust Mark's image and texts. |
| `listOfCertifiedWalletsURL` | The EU list | The "EUDI Wallet Provider Trusted List" link. |
| `walletSolutionInfoPageURL` | An address with the placeholder `WALLET_SOLUTION_ID` | The "Certification information page" link. |

The resource is loaded each time, not bundled. A relative `image.url` is resolved against its address, and
the image can be an SVG. For information that changes at run time, use `.dynamic(provider:)` with a
`TrustMarkProvider`.

Showing the Trust Mark does not check that the wallet is certified. See
[Trust Mark Deployment](GO_LIVE.md#trust-mark-deployment).

## Theme

Colors, fonts, shapes, images, the app icon, the app name and the look of the signing screens are described
in [THEMING.md](THEMING.md).

## Production reference

The production values are in the go-live guide; the last column links to them.

| Setting | File | Production value |
| --- | --- | --- |
| Build variant and type | `Wallet/Config/*.xcconfig`, `ConfigLogic.swift` | [Step 1](GO_LIVE.md#step-1-create-the-production-build) |
| Bundle identifiers, names, signing | Xcode project | [Step 2](GO_LIVE.md#step-2-identity-branding-and-signing) |
| `trustConfiguration` and certificates | `WalletKitConfig.swift`, `Wallet/Certificate` | [Trust Store](GO_LIVE.md#trust-store) |
| `validateIssuerRegistrationCertificate` | `WalletKitConfig.swift` | [Registration Certificates](GO_LIVE.md#registration-certificates-the-second-trust-layer) |
| `issuersConfig`, `documentsCategories` | `WalletKitConfig.swift` | [Issuer Configuration](GO_LIVE.md#issuer-configuration) |
| `walletProviderAttestationUrl` | `WalletProviderAttestationConfig.swift` | [Wallet Provider Attestation](GO_LIVE.md#wallet-provider-attestation) |
| `userAuthenticationRequired` | `WalletKitConfig.swift` | [User Authentication](GO_LIVE.md#user-authentication-for-walletkit-storage) |
| `keyOptions` | `WalletKitConfig.swift` | [Attestation Key Options](GO_LIVE.md#attestation-key-options) |
| `documentIssuanceConfig` | `WalletKitConfig.swift` | [Document Issuance Rules](GO_LIVE.md#document-issuance-rules) |
| `deferredIssuanceConfig` | `WalletKitConfig.swift` | [Deferred Issuance](GO_LIVE.md#deferred-issuance) |
| `revocationIntervalSeconds`, `workerStopTimeoutSeconds` | `WalletKitConfig.swift` | [Revocation](GO_LIVE.md#revocation-and-status-checking) |
| `vpConfig`, `supportedTransactionDataTypes` | `WalletKitConfig.swift` | [OpenID4VP](GO_LIVE.md#openid4vp) |
| `userImageClaimKeys` | `ConfigUiLogic.swift` | [OpenID4VP](GO_LIVE.md#openid4vp) |
| Extension identifiers and document types | Xcode project, both entitlements files | [Digital Credentials API](GO_LIVE.md#digital-credentials-api) |
| URL schemes | `Wallet.plist`, `DeepLink.swift` | [Deep Links](GO_LIVE.md#deep-links-and-redirect-uris) |
| `rssps`, `printLogs` | `RQESConfig.swift` | [RQES](GO_LIVE.md#rqes-configuration) |
| `trustMarkSource` | `WalletKitConfig.swift` | [Trust Mark](GO_LIVE.md#trust-mark-deployment) |
| `forcePidActivation` | `ConfigLogic.swift` | [Document Issuance Rules](GO_LIVE.md#document-issuance-rules) |
| `keyChainConfig` | `ConfigLogic.swift` | [Keychain](GO_LIVE.md#keychain) |
| `maxFailedPinAttempts`, `pinLockoutDurations` | `AuthenticationConfig.swift` | [PIN Throttle](GO_LIVE.md#pin-throttle-and-lockout) |
| `commonPins`, `requireDeviceSecure` | `AuthenticationConfig.swift` | [Authentication](GO_LIVE.md#authentication-and-biometrics) |
| Session lock times and lists | `AuthenticationConfig.swift`, `ConfigUiLogic.swift` | [Authentication](GO_LIVE.md#authentication-and-biometrics) |
| `logFileName`, `transactionLogger` | `WalletKitConfig.swift` | [Logging And Audit](GO_LIVE.md#logging-and-audit) |
| `hideContentWhileCaptured` | `ConfigUiLogic.swift` | [Screenshots](GO_LIVE.md#screenshots-screen-recording-and-sensitive-ui) |
| `analyticsProviders` | `AnalyticsConfig.swift` | [Analytics](GO_LIVE.md#analytics-and-telemetry) |
| `requestTimeout`, `resourceTimeout` | `NetworkConfig.swift` | [Network Security](GO_LIVE.md#network-security) |
