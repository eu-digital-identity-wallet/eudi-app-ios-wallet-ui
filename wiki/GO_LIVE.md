# EUDI iOS Wallet Go-Live Guide

This guide shows how to turn the reference wallet into a production wallet: what to change, where, which
value to use and how to check it. What each setting does is in [CONFIGURATION.md](CONFIGURATION.md).
Building is in [HOW_TO_BUILD.md](HOW_TO_BUILD.md) and rebranding in [THEMING.md](THEMING.md).

## Table of contents

* [Before You Start](#before-you-start)
* [Go-Live Checklist](#go-live-checklist)
* [Step 1: Create The Production Build](#step-1-create-the-production-build)
* [Step 2: Identity, Branding And Signing](#step-2-identity-branding-and-signing)
* [Step 3: Trust](#step-3-trust)
* [Step 4: Issuers, Wallet Provider And Keys](#step-4-issuers-wallet-provider-and-keys)
* [Step 5: Presentation And Entry Points](#step-5-presentation-and-entry-points)
* [Step 6: Signing And Trust Mark](#step-6-signing-and-trust-mark)
* [Step 7: Data, Session And Network](#step-7-data-session-and-network)
* [Step 8: App Hardening](#step-8-app-hardening)
* [What Your Backends Must Provide](#what-your-backends-must-provide)
* [Test Before Release](#test-before-release)
* [OWASP MASVS Production Alignment](#owasp-masvs-production-alignment)
* [Release And Operate](#release-and-operate)
* [Reference Links](#reference-links)

## Before You Start

This guide is for the teams that build and run a production wallet: Member State and wallet provider
teams, iOS developers, integrators of issuers, verifiers and signing services, and the people responsible
for security, privacy and releases.

The reference wallet is not ready for production as delivered. It uses test services, test trust anchors
and settings chosen for development. Do not publish `Release Dev` or `Release Demo`. Create a production
build, replace every test value, assess the result against OWASP MASVS, add app hardening and run a
formal release process.

This guide is a work plan. It is not a certification and does not replace a security assessment.

### Out Of Scope

The Member State or wallet provider must design, build and approve these:

* Enrolment and identity proofing before a PID is issued, including selfie or video capture, liveness
  detection, document scanning, face matching and registry lookup.
* The contract between the wallet, the issuer and any identity-proofing or population-register service.
* Legal certification, conformity assessment, supervisory approval and governance.
* The production issuer, verifier, Wallet Provider, signing and status-list services.
* Wallets for other platforms.
* Migration from an existing wallet.

Connect identity proofing through the issuer. The app should receive only the credential offer,
authorization redirect or issuer entry point that follows it.

## Go-Live Checklist

Do not publish until every row is true.

| Area | Required outcome | Step |
| --- | --- | --- |
| Production build | Only a `PROD` variant exists, in the app and the extension. `Release Prod` is the only release artifact. | [1](#step-1-create-the-production-build) |
| Test values | No test URL, secret, client identifier or certificate is left. The automated checks pass. | [Checks](#automated-checks) |
| Dependencies | Versions are pinned and reviewed. A list of all components (SBOM) exists. | [1](#dependencies) |
| Pipeline | The release pipeline is controlled and holds its keys in secret storage. | [1](#release-pipeline) |
| Identity | Bundle identifiers, name, icon, team and App Store record are final. | [2](#step-2-identity-branding-and-signing) |
| Branding | No reference branding is left. Contrast meets accessibility targets. | [2](#step-2-identity-branding-and-signing) |
| Signing | Certificates, profiles and capabilities of both targets are controlled and documented. | [2](#signing) |
| Trust anchors | Production lists and anchors only. The lists' signer is anchored. Revocation is checked. | [3](#trust-store) |
| Reader authentication | Untrusted readers are refused. The decision to accept readers without authentication is recorded. | [3](#trust-store) |
| Registration certificates | The check is on. Every issuer and verifier is registered for what it does. | [3](#registration-certificates-the-second-trust-layer) |
| Issuers | Only approved production issuers are configured. | [4](#issuer-configuration) |
| Wallet Provider | The production service validates the app, not only its keys. | [4](#wallet-provider-attestation) |
| Document keys | Key and storage settings meet the assurance level of each document. | [4](#attestation-key-options) |
| Issuance rules | Batch size, credential policy and re-issue are decided. | [4](#document-issuance-rules) |
| Status lists | Signed by a trusted signer, and checked for every document that has a status. | [4](#revocation-and-status-checking) |
| Presentation | Verifier schemes and transaction data types are approved. | [5](#openid4vp) |
| Document provider | The extension offers only approved document types. | [5](#digital-credentials-api) |
| Relay risk | The risk is documented, and controls or acceptance are recorded per scenario. | [5](#relay-attack-risk-in-presentation-flows) |
| Deep links | Schemes and redirect addresses are your own, registered and threat-modelled. | [5](#deep-links-and-redirect-uris) |
| Permissions and manifests | Usage texts, entitlements, the export flag and privacy manifests are correct. | [5](#entitlements-plist-values-and-permissions) |
| Remote signing | Production signing service. The test secret `somesecret2` is gone, and the app holds no client secret. | [6](#rqes-configuration) |
| Trust Mark | Shows your wallet's real certification. | [6](#trust-mark-deployment) |
| Secrets | No production secret in Swift, plist, `.xcconfig` or build settings. | [Checks](#automated-checks) |
| Stored data | Keychain, database and shared container are protected and survive an update. | [7](#keychain) |
| Authentication | PIN, lockout, biometrics, passcode and session lock policies are approved. | [7](#authentication-and-biometrics) |
| Deletion and reset | Users can delete documents, history entries and the whole wallet. Recovery is defined. | [7](#data-deletion-and-factory-reset) |
| Logs | Production logs hold no personal data, credentials, tokens or keys. | [7](#logging-and-audit) |
| Screen capture | `hideContentWhileCaptured` is `true`. | [7](#screenshots-screen-recording-and-sensitive-ui) |
| Network | HTTPS only, App Transport Security on, pinning decided. | [7](#network-security) |
| App hardening | A hardening path is in place and the backend enforces it. | [8](#step-8-app-hardening) |
| End-to-end tests | Issuers, verifiers, Wallet Provider, extension and signing service pass. | [Tests](#test-before-release) |
| MASVS | Every control group has evidence. Remaining risks are accepted. | [MASVS](#owasp-masvs-production-alignment) |
| Privacy | The data protection impact assessment (DPIA), privacy notice, retention rules and App Store labels are complete. | [MASVS](#owasp-masvs-production-alignment) |
| Operations | Monitoring, incident response, certificate rotation and an emergency update path exist. | [Operate](#release-and-operate) |

## Step 1: Create The Production Build

The reference build chooses its values at run time from two entries of `Info.plist`, `Build Type` and
`Build Variant`. The app's entries come from its `.xcconfig` files. The extension has neither entry and
no `.xcconfig` file, so it always runs with the `Dev` values.

In a production fork, replace the test variants instead of adding one beside them. Otherwise the test
addresses stay in the app, even though it does not use them. Keep test builds in a separate branch.

### Replace The Variants In Code

1. In `Modules/logic-business/Sources/Config/ConfigLogic.swift`, leave one variant:

   ```swift
   public enum AppBuildVariant: String, Sendable {
     case PROD
   }
   ```

2. Build. The compiler now lists every place that uses a variant. Give each one a production value:

   | Place | File |
   | --- | --- |
   | `WalletKitConfigImpl.issuersConfig` | `Modules/logic-core/Sources/Config/WalletKitConfig.swift` |
   | `WalletKitConfigImpl.documentIssuanceConfig` | The same file |
   | `WalletProviderAttestationConfigImpl.walletProviderAttestationUrl` | `Modules/logic-core/Sources/Config/WalletProviderAttestationConfig.swift` |
   | `RQESConfig.rssps` | `Modules/logic-business/Sources/Config/RQESConfig.swift` |
   | `getBuildVariant()`, the fallback value | `Modules/logic-business/Sources/Extension/ConfigLogic+Extensions.swift` |

   A normal build does not compile the tests. Change the variant in
   `Modules/logic-business/Tests/Config/TestRQESConfig.swift` too.

3. The compiler does not list the settings that have one value for every build. Change these yourself:

   | Setting | File | Step |
   | --- | --- | --- |
   | `trustConfiguration` | `WalletKitConfig.swift` | [Trust Store](#trust-store) |
   | `loteSignerTrustAnchors` | `WalletKitConfig.swift` | [Trust Store](#trust-store) |
   | `staticRootCertificates` | `WalletKitConfig.swift` | [Trust Store](#trust-store) |
   | `validateIssuerRegistrationCertificate` | `WalletKitConfig.swift` | [Registration Certificates](#registration-certificates-the-second-trust-layer) |
   | `documentsCategories` | `WalletKitConfig.swift` | [Issuer Configuration](#issuer-configuration) |
   | `vpConfig`, `supportedTransactionDataTypes` | `WalletKitConfig.swift` | [OpenID4VP](#openid4vp) |
   | `keyOptions` | `WalletKitConfig.swift` | [Attestation Key Options](#attestation-key-options) |
   | `userAuthenticationRequired` | `WalletKitConfig.swift` | [User Authentication](#user-authentication-for-walletkit-storage) |
   | `trustMarkSource` | `WalletKitConfig.swift` | [Trust Mark](#trust-mark-deployment) |
   | `hideContentWhileCaptured` | `ConfigUiLogic.swift` | [Screenshots](#screenshots-screen-recording-and-sensitive-ui) |
   | `requireDeviceSecure` | `AuthenticationConfig.swift` | [Authentication](#authentication-and-biometrics) |

### Create The Configurations And The Scheme

1. Create `Wallet/Config/WalletProd.xcconfig` and `Wallet/Config/WalletProdRelease.xcconfig`:

   ```text
   BUILD_TYPE = RELEASE
   BUILD_VARIANT = PROD
   CHANGELOG_URL = https:/$()/wallet.example.com/releases
   ```

   Use `BUILD_TYPE = DEBUG` in the first file. In an `.xcconfig` file `//` starts a comment, so write
   `https:/$()/`. Leave out `CHANGELOG_URL` to hide "Changelog" in Settings. Put no secret in these files:
   their values can be read from the app.

2. In the project's settings, duplicate `Debug Demo` as `Debug Prod` and `Release Demo` as `Release Prod`.
3. Assign `WalletProd.xcconfig` to `Debug Prod` and `WalletProdRelease.xcconfig` to `Release Prod`, for the
   `EudiWallet` target **and** the `EudiReferenceWalletIDProvider` target.
4. Add the two entries to `EudiReferenceWalletIDProvider/WalletIdProvider.plist`, as `Wallet/Wallet.plist`
   has them. Without them the settings of step 3 do not reach the extension:

   ```xml
   <key>Build Type</key>
   <string>$(BUILD_TYPE)</string>
   <key>Build Variant</key>
   <string>$(BUILD_VARIANT)</string>
   ```

5. Create a shared scheme `EUDI Wallet Prod`. Use `Debug Prod` for Run, Test and Analyze, and `Release Prod`
   for Profile and Archive. Commit it from `EudiReferenceWallet.xcodeproj/xcshareddata/xcschemes`.
6. Delete the `Dev` and `Demo` configurations, schemes and `.xcconfig` files. A build that still names one
   of these variants would run with the production values. Change `app_scheme` in `.github/workflows/sonar.yml` to
   the new scheme.

### Remove The Test Certificates

1. Remove the eight test files from the app target's Copy Bundle Resources phase and from
   `Wallet/Certificate`: `r45_staging.der` and the seven `pidissuerca02_*.der`.
2. Add your own certificates in their place and name them in the code; see [Trust Store](#trust-store).

### Build And Check

To see that the code compiles, build the `Release Prod` configuration with `CODE_SIGNING_ALLOWED=NO`. The archive
needs the identifiers, team and profiles of [Step 2](#step-2-identity-branding-and-signing), and the automated
checks pass only when Steps 2 to 7 are done. Then run:

```bash
xcodebuild \
  -project EudiReferenceWallet.xcodeproj \
  -scheme "EUDI Wallet Prod" \
  -configuration "Release Prod" \
  -destination "generic/platform=iOS" \
  -archivePath build/EudiWalletProd.xcarchive \
  clean archive

xcodebuild \
  -exportArchive \
  -archivePath build/EudiWalletProd.xcarchive \
  -exportPath build/export \
  -exportOptionsPlist ExportOptionsProd.plist
```

`ExportOptionsProd.plist` is yours. It must map both bundle identifiers to their provisioning profiles.
Flags for a build server are in [HOW_TO_BUILD.md](HOW_TO_BUILD.md#build-commands).

Check that both bundles are production builds. Each command must print `PROD`:

```bash
APP=build/EudiWalletProd.xcarchive/Products/Applications/EudiWallet.app
plutil -extract "Build Variant" raw "$APP/Info.plist"
plutil -extract "Build Variant" raw "$APP/Extensions/EudiReferenceWalletIDProvider.appex/Info.plist"
```

Repeat with `"Build Type"`, which must print `RELEASE`. Then run the [Automated Checks](#automated-checks).

### Release Pipeline

The `deploy` lane in `fastlane/Fastfile` is a starting point. Its variables, the extension's profile and
its side effects are in [fastlane/USAGE.md](../fastlane/USAGE.md). A production pipeline must:

* Build the production scheme from a clean checkout.
* Stop when a test value is found, before anything is uploaded.
* Run the tests, static analysis, a dependency scan, a secret scan and the entitlement checks first. The
  repository has a static analysis workflow (`.github/workflows/sonar.yml`) and rules for a secret scanner
  (`security/gitleaks/gitleaks.toml`), but no dependency scan and no job that runs the secret scanner.
* Keep signing certificates, profiles and App Store Connect keys in secret storage, never in Git.
* Keep the evidence listed in [Release Evidence](#release-evidence).

### Dependencies

* Use released versions. Allow a branch or commit dependency only with an approved, pinned commit.
* Keep `Package.resolved` in Git and review its changes.
* Follow the security advisories of WalletKit, the OpenID4VCI, OpenID4VP, ISO 18013-5 and RQES libraries, and
  Xcode. Agree how fast updates must follow.
* Create an SBOM and run a dependency scan for every release. Include indirect dependencies.

## Step 2: Identity, Branding And Signing

Change these build settings in both targets:

| Setting | Production value |
| --- | --- |
| `PRODUCT_BUNDLE_IDENTIFIER` (app) | Your final identifier, without `.dev` or `.demo`. A change after release makes a different app. |
| `PRODUCT_BUNDLE_IDENTIFIER` (extension) | The app's identifier plus one component. |
| `SHARED_APP_GROUP_IDENTIFIER` (extension) | The app's identifier. |
| `INFOPLIST_KEY_CFBundleDisplayName` | The approved name of the wallet. The extension has a name of its own to replace. |
| `ASSETCATALOG_COMPILER_APPICON_NAME` | Your icon set in `Wallet/Assets.xcassets`. |
| `DEVELOPMENT_TEAM` | Your production team. |
| `CODE_SIGN_IDENTITY` | Your distribution certificate for release builds. |
| `MARKETING_VERSION` | Your public version number. |
| `CURRENT_PROJECT_VERSION`, and `CFBundleVersion` in both plist files | A build number that always grows. |
| `INFOPLIST_KEY_LSApplicationCategoryType` | The App Store category; `public.app-category.productivity` ships. |
| `IPHONEOS_DEPLOYMENT_TARGET` | iOS 17 for the app and iOS 26 for the extension, or higher if your support policy says so. |

Also:

* Give test builds another name, icon and bundle identifier, so that users and testers can tell them apart.
* Rename two internal names that start with `eu.europa.ec.euidi`: `biometryKey` in `KeyChainController.swift`
  and `probeAccount` in `Bundle+Extensions.swift`, where a comment names a test identifier too. The
  [Automated Checks](#automated-checks) report them otherwise. Do it before the first release: a later change of
  `biometryKey` stops biometric unlock until each user turns it off and on again.
* Have legal and privacy teams review the App Store metadata, privacy labels, support address and age rating.

### Branding

Follow [THEMING.md](THEMING.md) for colors, fonts, shapes, logos, the app icon, the start-up screen and the
look of the signing screens. Before release:

* No reference name, icon, logo, color or start-up screen is left.
* Light and dark colors are both set, and text contrast meets WCAG AA.
* The signing screens match your brand, or the SDK's own look is accepted.
* The [production and accessibility checklist](THEMING.md#production-and-accessibility-checklist) is done.

### Signing

1. Create explicit App IDs for the app and the extension.
2. Enable these capabilities on both: Keychain Sharing, App Groups and Digital Credentials API – Mobile
   Document Provider. Apple must approve the last one.
3. Create distribution profiles for both. Set each name in `PROVISIONING_PROFILE_SPECIFIER` of its target;
   both targets sign manually. `CODE_SIGN_IDENTITY`, `DEVELOPMENT_TEAM` and `PROVISIONING_PROFILE_SPECIFIER` each
   have a second value for "Any iOS SDK". Device builds use that one, so change both.
4. Check that the Keychain group and the App Group of both targets are the same; see
   [the extension setup](CONFIGURATION.md#step-by-step-setup).
5. Keep `.p12`, `.cer`, `.mobileprovision` and App Store Connect keys out of Git.

Check the signed archive and keep the output as evidence:

```bash
codesign -d --entitlements - --xml "$APP"
codesign -d --entitlements - --xml "$APP/Extensions/EudiReferenceWalletIDProvider.appex"
```

## Step 3: Trust

An access certificate says who a verifier or issuer is. A registration certificate says what it is registered to
do. The wallet checks both, and the signers of documents, against trusted lists that the scheme operator signs.

### Trust Store

`WalletKitConfig.trustConfiguration` in `Modules/logic-core/Sources/Config/WalletKitConfig.swift` holds the
trusted lists, the fallback anchors and the policies. The shipped lists and certificates belong to the test
environment. [CONFIGURATION.md](CONFIGURATION.md#trust) explains each field and has a sample.

**Trust sources**

| Field | Production value |
| --- | --- |
| `loteLocations` | The trusted lists of your scheme operator: PID, access certificates, registration certificates and the attestations you accept. |
| `loteSignerTrustAnchors` | The operator's list-signing certificate, or a CA that issues only list-signing certificates. |
| `contextTypeMappings` | Every document type that your lists cover. |
| `revocationPolicy`, on both sources | Not `.disabled`. Choose the method your PKI serves. |
| `staticRootCertificates` | Only the anchors approved for launch. |

* A CA that also issues other certificates is not a safe list-signer anchor: any certificate it issues could
  then sign a list.
* Leave `EtsiTrustSource.customJwtSignatureVerifier` unset. It replaces the check of the lists' signer.
* Without a list-signer anchor, or with one that is not a DER certificate, every list is rejected. A name without a
  file is skipped without an error, so a missing second anchor shows only when the operator changes the signer.
  Test that the release build contains every anchor and that the lists load.
* The fallback anchors cover issued documents and their status lists only. Verifiers, signed issuer metadata
  and registration certificates need the lists. While these cannot be loaded, the wallet refuses issuance and
  every verifier that authenticates.
* With a `revocationPolicy` other than `.disabled`, every certificate below a list entry must have an answer
  from its OCSP responder or CRL. An unreachable service counts as not trusted. The policies that use CRLs
  also need a `crlChecker` that you supply.
* iOS makes the OCSP requests itself, outside the app's network session. Do not count on App Transport
  Security for them.

**Policies**

`.enforce` refuses what is not trusted. `.warning` only informs: the document is stored or the request goes
on, and an untrusted document signer is not even shown to the user.

| Field | Shipped | Production value |
| --- | --- | --- |
| `docTypePolicies` | PID `.enforce` | `.enforce` for the PID and for every type in `contextTypeMappings`. |
| `defaultPolicy` | `.warning` | `.enforce` once every issued type is mapped. Until then record why it is `.warning`. |
| `requireSignedMetadata` | `true` | `true`. |
| `readerTrustPolicy` | `.enforce` | `.enforce`. |
| `statusTrustPolicy` | `.warning` | `.enforce` once every type with a status list is mapped and its status signer validates. |
| `wrprcVciTrustPolicy` | `.enforce` | `.enforce`. |
| `wrprcVpTrustPolicy` | `.warning` | `.warning`, so that the user sees the request and its warning. |
| `sdJwtMetadataKeyIssuers` | Empty | Empty. An issuer listed here is accepted without a check against a trusted list. |

* A type that no source maps cannot be validated, so `.enforce` refuses it. Map it first, then enforce it.
* Every issuer of SD-JWT documents must send an `x5c` certificate chain. An SD-JWT PID without one is refused.
* A proximity reader that authenticates must chain to an entry of `wrpacProviders` and meet the ETSI
  certificate profile. There is no option to relax the profile. It must sign each document request: the wallet
  refuses a request that uses `readerAuthAll`.
* A proximity reader that sends no authentication is not refused by any setting. The user must accept a warning
  that its identity could not be verified. Decide whether your policy accepts such readers, and record it.
* Status-list issuers should set `exp`. The wallet refuses a list after its `exp`, but accepts a list that
  has only `ttl`, however old it is.

**Certificates**

* For each certificate, record the owner, source, fingerprint, serial number, validity and rotation plan. Use
  clear file names, for example `ms_iaca_2026.der`.
* Keep public anchors in Git only if your policy allows it, and never a private key.
* Plan the rotation before a certificate expires. Ship a new list-signer anchor before the operator signs
  with the new certificate.
* Define how to withdraw trust in an emergency, with an app update if an anchor is in the app.
* Test in the pipeline that the build contains the expected anchors and no test anchor; see
  [Automated Checks](#automated-checks).

### Registration Certificates: The Second Trust Layer

The check of registration certificates is off by default in the reference wallet. Turn it on in production:

1. Set `wrprcProviders` to the production list of registration certificate providers. It is the only trust
   source for this check.
2. Return `true` from `WalletKitConfigImpl.validateIssuerRegistrationCertificate` and remove the "Check
   Registration Certificates" switch from `SettingsViewModel.buildUi()`. This is the stricter choice: while the
   switch is there, any user can turn the check off. If you keep it, set its default to `true` in
   `PrefsController.swift`.
3. Confirm that every issuer publishes its registration in `issuer_info`, and that the registered scope covers
   every document it offers. Otherwise the wallet refuses the issuance.
4. Confirm that every verifier sends its registration certificate and asks only for what it is registered for.
   Otherwise the user must accept a warning before sharing. A reader in person that sends no registration
   certificate gets no warning, so check this when you approve the reader.
5. Make the status service of the registration certificates as available as the issuers. While it cannot be
   reached, issuance is refused.

Check both directions: a registered party succeeds. One that is unregistered, expired or outside its scope is
refused on issuance and shown with a warning on presentation, except a reader in person that sends no registration
certificate.

## Step 4: Issuers, Wallet Provider And Keys

### Issuer Configuration

`WalletKitConfig.issuersConfig` lists the issuers. [CONFIGURATION.md](CONFIGURATION.md#issuers) describes every
parameter and has a sample entry.

| Parameter | Production value |
| --- | --- |
| `credentialIssuerURL` | The issuer's address, written exactly as the `credential_issuer` in its metadata, trailing slash included. |
| `clientId` | The client identifier registered for your wallet. |
| `keyAttestationsConfig` | Your Wallet Provider. Keep `popKeyOptions`, so that the key stays in the Secure Enclave. |
| `authFlowRedirectionURI` | A redirect address with a scheme that only your wallet uses, registered at the issuer. |
| `parUsage` | `.required(authorizationCodeDPoPBinding: true)` |
| `requireDpop` | `true` |
| `dpopKeyOptions` | The Secure Enclave, if your policy asks for a hardware key. |
| `allowPlainJwtProof` | `false`. `true` only for an issuer without key attestation, after a documented risk decision. |
| `issuerMetadataPolicy` | `trustConfiguration.issuerMetadataPolicy` |
| `validateRegistrationCertificate` | `validateIssuerRegistrationCertificate` |
| `encryptionSupportConfig` | `.required` if every issuer supports encrypted responses, otherwise `.supported`. |
| `authResponseIssChecking` | `.ifSupported`, or `.required` once every authorization server supports it. |
| `rejectMissingMandatoryClaims` | `true` if a document without its mandatory claims must be refused. Test it with every issuer. |
| `logoOrigins` | Only the origins that serve the issuer's logo. |

* Use HTTPS, and no test or staging issuer.
* Confirm that the metadata lists only production documents, and that each issued document has the `doctype` or
  `vct` of the configuration it was requested for. The wallet refuses any other.
* Confirm that signing keys, status services and certificate chains are production ones.
* Ask issuers to set `exp` in SD-JWT documents. Without it the wallet offers the document with no end date.
* Agree the parameters above with each issuer in writing.
* Leave `authorizationFlowHandler` unset, or show the sign-in in `ASWebAuthenticationSession` or the system
  browser. The system browser needs extra code; see [Issuers](CONFIGURATION.md#issuers). Never use an embedded
  web view (RFC 8252). The default sheet shares Safari's cookies, so an issuer
  can recognise a returning browser. A custom handler can set `prefersEphemeralWebBrowserSession` to prevent
  this; users then sign in each time.
* Keep only supported types in `documentsCategories`, and have the group names reviewed in every language.

### Wallet Provider Attestation

Issuers trust the wallet because the Wallet Provider attests it and its keys. Set
`WalletProviderAttestationConfigImpl.walletProviderAttestationUrl` to your production service. Changing the
address is not enough.

As shipped, the wallet sends only public keys, and a nonce when it has one, to `wallet-instance-attestation/jwk` and
`key-attestation/jwk-set`. These plain-JWK endpoints prove nothing about the app: anyone can call them with
any key. They do not show that a key was made in the Secure Enclave, belongs to your app or comes from a
device that is not compromised. Do not use them in production without strong validation in front of them.

For production:

* Bind the attestation to your app with App Attest or DeviceCheck, or with another mechanism that the backend
  verifies. See [Hardening Path A](#hardening-path-a-apple-app-attest-and-devicecheck).
* The backend must check the bundle identifier, Team ID, app version, integrity evidence, key evidence and a
  fresh nonce, and must refuse replays. A failed check must stop issuance and signing where your policy says so.
* If your service expects other requests, change `WalletAttestationApi.swift` and
  `WalletKitAttestationProviderImpl` together with their tests. They must still return a wallet instance
  attestation and a key attestation.
* Use HTTPS, a host that the wallet provider controls, and monitoring. Issuance stops when this service does.

### User Authentication For WalletKit Storage

`WalletKitConfig.userAuthenticationRequired` ships as `false`: the wallet's own PIN or biometrics protect the
documents. This is not a recommendation for a PID at level of assurance High (LoA High) or another
high-assurance document.

* Set it to `true` for these documents, unless an approved remote, hardware-backed key service replaces the
  local keys.
* It covers presentation from the app only. For issuance, also set `userAuthenticationRequired: true` in the
  `config` of every entry in `issuersConfig`. The extension asks for the wallet's PIN or biometrics instead.
* Decide what happens on a device without a passcode or biometrics.
* Test issuance, batches, deferred issuance, re-issue, presentation and the extension with the value you
  choose, and count the prompts. If there are too many, reduce them only in a way your assurance policy
  approves.
* Record the decision and its effect on users.

This setting guards presentation from the app. The next one guards each use of a key.

### Attestation Key Options

`WalletKitConfig.keyOptions` sets how the document keys are created. It ships as `.P256` in the Secure Enclave
with `accessControl: .empty`. `.empty` applies no constraint: the key signs without asking the user. The shipped
values are not a recommendation for a LoA High PID.

| Field | Production value |
| --- | --- |
| `secureAreaName`, `curve` | `SecureEnclaveSecureArea.name` and `.P256` for high-assurance documents. |
| `accessControl` | `.requireUserPresence` for a LoA High PID and similar documents. |
| `accessProtection` | Unset, which is `.whenPasscodeSetThisDeviceOnly`. Any other value must end in `ThisDeviceOnly`. |

* Decide per document type. If the PID needs stricter keys than others, add options per type; see
  [CONFIGURATION.md](CONFIGURATION.md#key-options).
* Treat document keys, wallet attestation keys and DPoP keys as separate classes with their own policy. The last
  two are set per issuer with `popKeyOptions` and `dpopKeyOptions`.
* If you replace WalletKit's storage or keys with a custom or remote service, use its extension points. Create
  protocol keys for each transaction and never store or share them. Test device lock, biometric change, app
  update, reinstall, restore, low storage and the extension. Replace the start-up check described in
  [PIN storage](CONFIGURATION.md#pin-storage) too.

### Document Issuance Rules

`WalletKitConfig.documentIssuanceConfig` sets how many copies of a document are issued and how they are used.

| Decision | Guidance |
| --- | --- |
| `credentialPolicy` | `.oneTimeUse` with a batch where presentations must not be linkable. `.rotateUse` with one copy shows the same key and issuer signature to every verifier until the document expires. |
| `batchSize` | The smallest number that covers normal use and time without network. Agree it with the issuer. |
| Re-issue triggers | Early enough that users never run out, without many unused copies. The remaining validity must be shorter than the validity that the issuer gives. |
| Key lifetime | The wallet sets no maximum age for a key. The issuer's validity period is the only limit, and nothing replaces keys after a suspected compromise. Decide whether you need more. |
| Background work | Re-issue runs only while the app is in front. Decide whether that is enough. |
| `ConfigLogic.forcePidActivation` | Whether users need a PID before they can use the wallet. Ships as `false`. |

Record why you chose each value.

### Deferred Issuance

`WalletKitConfig.deferredIssuanceConfig` sets how long the wallet waits before it asks for a deferred document
again.

* Agree `initialPollingDelaySeconds` and `failureRetryDelaySeconds` with your issuers. Short values load their
  service.
* Confirm that issuers send an `interval` with every deferred and pending answer, and `Retry-After` with a 429.
* An issuer should be able to deliver the same document twice. If the wallet refuses or loses the first answer,
  it asks again.
* A document that can no longer be issued stays in the list as "Issuance failed" until the user deletes it.
  Decide how you explain this to users.

### Revocation And Status Checking

`WalletKitConfig.revocationIntervalSeconds` sets how often the wallet checks the status of its documents while
it is in use.

* Confirm which documents have a status and that every status service is available.
* Choose an interval that balances speed, cost and privacy. The wallet keeps a status list until its `ttl` or
  `exp`, so a shorter interval does not show a change sooner than the list allows.
* Set `statusTrustPolicy` as described in [Trust Store](#trust-store).
* Prepare user support for these rules. A revoked document stays revoked. A suspended document works again when
  its status is valid. A status the wallet does not know blocks the document. A status that cannot be fetched
  blocks nothing: the last known state stays, with a notice in the document's details.
* A blocked document cannot be presented, offered through the Digital Credentials API or re-issued.

## Step 5: Presentation And Entry Points

### OpenID4VP

`WalletKitConfig.vpConfig` sets how verifiers identify themselves; see
[CONFIGURATION.md](CONFIGURATION.md#presentation).

| Setting | Production value |
| --- | --- |
| `clientIdSchemes` | `.x509SanDns` or `.x509Hash`, as your ecosystem requires. `.preregistered` for a closed pilot. Never `.redirectUri`. |
| `supportedTransactionDataTypes` | Only the types your use cases need. An empty list refuses every request with transaction data. |
| `validateRegistrationCertificate` | `validateIssuerRegistrationCertificate` |
| `errorDispatchPolicy` | `.onlyAuthenticatedClients`, to send no error to a verifier that did not authenticate. |
| `ConfigUiLogic.userImageClaimKeys` | Every claim of your documents that holds a picture of the user. |

Verifiers must meet these conditions:

* The request object has the header `typ: oauth-authz-req+jwt` and an ES256 signature.
* With `request_uri_method=post`, the request object is also encrypted to the key the wallet sends.
* Their access certificate chains to `wrpacProviders`.
* A preregistered verifier has its official name, its production keys and the right signing algorithm in the app.

Do not add a transaction data type that the request screen cannot show. The wallet declines a request whose
transaction data it cannot show in full. The line "Trust framework: eIDAS" on that screen is a fixed label. It
does not prove that a verifier or document was checked.

### Digital Credentials API

The `EudiReferenceWalletIDProvider` extension answers requests from apps and websites on iOS 26 and later.

1. Set up identifiers, groups and profiles as in
   [CONFIGURATION.md](CONFIGURATION.md#digital-credentials-api).
2. List only approved document types, the same in `EudiWallet.entitlements` and
   `EudiReferenceWalletIDProvider.entitlements`. Five types ship.
3. Decide how to handle an unverified requester. The extension does not check who asks. It shows a warning that
   the user must accept. If your policy needs a verified requester, check the whole certificate chain in the
   request's `requestAuthentications` against your trusted list. The extension reads the request in
   `DcApiDocumentRequest`. Add the result to `DocumentProviderMatch`, and only then set
   `isRelyingPartyVerified` in `RequestAuthorizationInteractor` (`feature-presentation`). Do not rely on
   `authorityKeyIdentifier`: it is copied from a certificate that nobody has checked. Add your list-signer
   certificates to the extension target too. Without them it rejects every list.
4. Decide whether the "Allow document requests from apps and websites (DC API)" switch should start on, as shipped.

### Relay Attack Risk In Presentation Flows

In a relay attack, someone forwards a live request from a verifier to another person's wallet and passes the
answer back. The answer is fresh and correctly signed, so checks of `nonce`, `state`, `client_id` and the session
transcript pass. Those checks stop replay. They do not prove that the holder is present.

The wallet cannot remove this risk alone. Decide and record for each scenario:

| Scenario | Decision |
| --- | --- |
| Age or single claim, online | Is the risk acceptable? If not, which extra control is needed? |
| In person, attended | Must the verifier ask for the portrait and compare it with the person? |
| Proximity | Is distance bounding or another proximity control needed? |
| Digital Credentials API | Does the website need account or transaction risk controls? |
| Unattended or high value | Which extra binding applies: device integrity, account risk, step-up, location? |
| Verifier onboarding | How does each verifier show that it handles the risk? |

Guidance for verifiers:

* Comparing the person with a disclosed portrait is the main practical defence in attended checks. Ask for it only
  where it is lawful and proportionate, not for a simple age check. The verifier's privacy notice must mention it.
* Do not treat a valid answer with an age or a single claim as proof that the person is present.
* A QR code, Bluetooth or the browser does not prove presence. Timing checks are weak signals.
* A timestamp or device signal counts only if it is signed and bound to the same transaction and a fresh nonce.
* Reject wrong or reused `nonce`, `state`, `client_id` and session values.

Keep as evidence: a threat model that separates replay, phishing and relay, the verifier policy, test results for
relayed requests, and the accepted risks.

### Deep Links And Redirect URIs

Any app can register the same custom scheme, so treat every link as untrusted.

* Keep only the schemes in `Wallet/Wallet.plist` that your protocols need. Keep `eu-eaap`: ETSI TS 119 472-2
  requires it, and Commission Implementing Regulation (EU) 2024/2982, as amended by (EU) 2026/1731, makes it
  binding.
* Use your own schemes where the protocol allows it, for example `com.example.wallet.openid4vp`, and for the RQES
  redirect. A scheme works only if its name contains the name of the flow; see
  [CONFIGURATION.md](CONFIGURATION.md#deep-link-schemes).
* Register every redirect address exactly at the issuer and the signing service.
* If you add universal links, add a route for them in `DeepLink.swift`. The wallet drops links it does not know.
* Threat-model same-device links, QR codes, browser returns and the extension. Test malformed, oversized and
  unexpected links.

### Entitlements, Plist Values And Permissions

| Item | Where | Production value |
| --- | --- | --- |
| Camera, Bluetooth and Face ID texts | `INFOPLIST_KEY_NSCameraUsageDescription`, `INFOPLIST_KEY_NSBluetoothAlwaysUsageDescription`, `INFOPLIST_KEY_NSFaceIDUsageDescription` | A clear reason in every supported language. |
| Keychain and App Groups | Both entitlements files | Your production groups. |
| Document types | Both entitlements files | The approved types, the same in both. |
| Encryption export | `ITSAppUsesNonExemptEncryption` in `Wallet.plist` and `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption` in the build settings | Your legal team's answer, the same in both. The shipped `false` may not apply. |
| Privacy manifests | `Wallet/PrivacyInfo.xcprivacy`, `EudiReferenceWalletIDProvider/PrivacyInfo.xcprivacy` | Updated when you add an SDK, analytics or an API that needs a reason. They must match the App Store privacy labels. |

## Step 6: Signing And Trust Mark

### RQES Configuration

Set the signing service in `RQESConfig.rssps`; see [CONFIGURATION.md](CONFIGURATION.md#remote-signing-rqes).

| Field | Production value |
| --- | --- |
| `rsspId`, `tsaUrl` | The service of your qualified trust service provider (QTSP) and its timestamp service, over HTTPS. |
| `clientId` | The identifier registered for your wallet. |
| `clientSecret` | An empty string. |
| `authFlowRedirectionURI` | Your own scheme, registered at the QTSP and in `Wallet.plist`. The scheme's name must contain `rqes`. |
| `hashAlgorithm` | As your signing policy says. |

* The app must hold no production client secret. A secret in an app can be read by anyone. The shipped value
  `somesecret2` is a test value. If the QTSP needs a confidential client, keep the secret on a backend and let the
  backend make those calls.
* The signing SDK signs at level B-B, without a timestamp: it does not use `tsaUrl` at present. Confirm with the
  QTSP that this meets your signing policy.
* Keep `printLogs` off in release builds, as shipped.

### Trust Mark Deployment

Set `WalletKitConfig.trustMarkSource` to your wallet's certification; see
[CONFIGURATION.md](CONFIGURATION.md#trust-mark).

* Replace the sample resource on `gist.githubusercontent.com` with the official one.
* Replace `WALLET_SOLUTION_ID` in the certification address with your wallet's identifier.
* Check that the image, text and both links match your wallet's real certification. The app does not verify them,
  and does not remove the mark when a certification ends.
* Decide whether users who update the app should see the introduction, and test it.

## Step 7: Data, Session And Network

### Keychain

The Keychain holds the documents, their keys, the PIN record, the lockout state and the biometric check.

* Keep a `ThisDeviceOnly` class in `KeyChainControllerImpl.accessibility`. The PIN record then cannot be
  restored to another device.
* Keep `keyChainConfig` in `ConfigLogicImpl` pointing at the group that the app and the extension share. Do not
  change its `documentStorageServiceName` after release without a migration: the wallet would not find its documents.
* Test the removal of the device passcode. iOS then deletes the documents, their keys and the biometric check.
  The PIN record stays, so the user logs in to a wallet without documents.
* The Keychain survives an uninstall. The first start after a reinstall deletes everything in it. Decide how
  users get their documents back.
* The PIN is stored as a PBKDF2-HMAC-SHA256 hash with a random salt. Measure `Constants.defaultIterations` in
  `KeychainPinStorageProvider.swift` on the slowest device you support. If your policy needs more, bind the check
  to a Secure Enclave key or use a memory-hard function in your own
  [PIN storage](CONFIGURATION.md#pin-storage).
* When the PIN record cannot be read, or documents exist without a PIN, the wallet shows an error with "Try
  again". It never offers a new PIN there. If the error stays, only a reinstall helps. Prepare user support for
  this.

### SwiftData Store

The database is `Storage/eudi_wallet.store` in the App Group container. It holds the transaction history,
bookmarks, status records and pending documents.

When the database cannot be opened or read, the wallet stops before login and offers "Try again" and "Delete
records". It never deletes the records by itself. "Delete records" starts an empty database and keeps the documents
and the PIN.

* "Delete records" also removes the revocation records. A revoked document can be shared again until the next
  successful status check. Decide whether your wallet must block documents until then.
* Prepare user support for this alert. The cause can also be full storage, so the records may still be intact.
* Set a file-protection class in `StorageConfigImpl.storeURL`
  (`Modules/logic-storage/Sources/Config/StorageConfig.swift`). None is set, so the iOS default applies: the file
  can be read from the first unlock after a restart. Check that the extension and the background checks can still
  open the database.
* The transaction history has no retention limit. Only the user deletes entries: one by one, with a wallet
  reset, or with "Delete records". Confirm that this meets your legal rules.
* The history holds the names of shared attributes, not their values. Transaction data is the exception: it is
  stored as received, including one-time passwords and documents inside a signing request. Decide whether to keep
  these.
* Nothing in the database shows that an entry was changed. Add a check if you need the history as evidence.
* The folder is excluded from backups, and documents are not restored either. Confirm this with an encrypted
  backup and restore on a device.
* Test the update from every version in use. Plan the migration before you change a stored model.
* Keep tokens, keys, personal data and document contents out of `UserDefaults`. The wallet stores only settings
  and counters there (`Prefs.Key`).

### PIN Throttle And Lockout

The wallet locks PIN entry after repeated wrong PINs; see [PIN lockout](CONFIGURATION.md#pin-lockout) for the
settings and the behaviour. Decide:

* Whether `maxFailedPinAttempts` and `pinLockoutDurations` meet your policy.
* What happens at the last level. As shipped it repeats without end. You may want a wipe, a stronger check or a
  support process.
* Which signals your backend needs. The lockout is local, and a reinstall removes it. Report repeated failures and
  lockouts, never PIN values.

### Authentication And Biometrics

| Decision | Setting or guidance |
| --- | --- |
| Which PINs are accepted | A PIN has six digits. Extend `commonPins` if your policy asks for more. |
| Device passcode | Set `requireDeviceSecure` to `true` if the wallet must not run without one. As shipped it only warns. |
| Session lock | Approve `backgroundLockTimeout`, `idleLockTimeout` and `protectedFlowLockTimeout`. |
| New screens | Add them to the lists in [Session lock](CONFIGURATION.md#session-lock). |
| Biometrics | Decide whether they are optional. Keep the PIN check when a user turns them on. |
| Changed Face ID or Touch ID data | Biometric unlock stops until the user turns it off and on again. Confirm that this suits your policy. |
| Passcode as fallback | The wallet offers none. The PIN is the fallback. |
| Sensitive operations | Sharing and the wallet reset ask for the PIN or biometrics. Adding a document and signing ask for nothing more after login. Deleting a document asks only for a confirmation. Add a check where your policy needs one. |
| Recovery | Define how a user who forgot the PIN gets a working wallet and documents again. |

### Data Deletion And Factory Reset

Users can delete one document, one history entry, or everything with "Reset wallet" in Settings. The reset asks
for the PIN or biometrics and deletes documents, keys, history, PIN, settings and temporary files. It also ends
a signing that is still open.

* If you store data elsewhere, add its deletion to `WalletResetControllerImpl` in `logic-authentication`. It
  clears the database, the wallet's Keychain items, its settings, and the Caches and temporary folders.
* The reset does not clear Safari's cookies from an issuer's sign-in, nor data that verifiers already received.
  Say in your privacy notice what a reset covers.
* The signing SDK keeps an open signing in memory until it ends, a new one starts, the wallet is reset or the app
  restarts. Until then the answer that the signing service still owes can continue it, also after a lock.
* Deleting documents does not inform issuers. Decide whether your backends must end the wallet's registration too.
* Describe deletion in the app's help and in the privacy notice.

### Logging And Audit

Release builds write no WalletKit log. Keep `logFileName` `nil` and `printLogs` off in release builds. Keep
`transactionLogger`.

These rules apply to every log of the app, the extension, the SDKs and your backends, and to the transaction
history where they fit:

* Define retention, access, export and deletion, and how you handle an incident with them.
* Never log personal data, document contents, request objects, tokens, authorization codes, signatures, keys or
  user decisions.
* Never log a full URL with its parameters, or the raw message of a protocol error.
* Log coarse events with a coarse cause, for example `issuance_failed`, `presentation_completed` or
  `revocation_status_refresh_failed`.
* Send logs to support only with the user's consent and after redaction.

### Screenshots, Screen Recording, And Sensitive UI

* Set `ConfigUiLogic.hideContentWhileCaptured` to `true`. A cover then hides every screen of the app and the
  extension, with sheets, alerts and the signing screens, while the screen is recorded, mirrored or shared, and in
  the app switcher.
* With `false`, only a blur protects the app switcher. The blur does not cover sheets, alerts, the signing screens
  or the extension.
* iOS cannot block a screenshot. Tell users not to take screenshots of their documents.
* Put no secrets or document data in notifications or on the clipboard.
* Check every screen you add in the app switcher and in a screen recording.

### Analytics And Telemetry

No analytics provider ships. If you [add one](CONFIGURATION.md#analytics):

* Collect coarse events only. Never collect personal data, claims, document identifiers, request contents, tokens
  or what a user decided.
* Ask for consent where the law requires it, and make analytics optional where your policy says so.
* Document retention, processors, transfers and user rights.
* Add the SDK to the privacy manifest and the App Store privacy labels.

### Network Security

* Use HTTPS for every address: issuers, verifiers, Wallet Provider, signing and timestamp services, trusted lists,
  status lists, changelog and analytics.
* Do not turn off App Transport Security. Keep exceptions narrow, documented and temporary.
* No code may accept a server certificate without checking it. The
  [self-signed certificate change](HOW_TO_BUILD.md#how-to-work-with-self-signed-certificates-on-ios) is for
  development only.
* Decide whether to pin certificates. If you do, plan backup pins and rotation. Pinning in
  `NetworkSessionProviderImpl` covers only the requests listed under [Network](CONFIGURATION.md#network).
* Test the TLS setup of every service automatically.

## Step 8: App Hardening

### App Attest, DeviceCheck, And App Hardening

An iOS app can be extracted, changed, signed again and run on a compromised device. The reference wallet has no
protection against this. Hardening does not make an attack impossible. It makes it harder, detects more and gives
your backend signals to act on.

Choose one path or combine them. Let the backend make the decision for high-risk operations. A check that only the
device makes can be removed.

### Hardening Path A: Apple App Attest And DeviceCheck

App Attest lets your backend check that a request comes from an unmodified copy of your app. DeviceCheck stores two
bits per device on Apple's servers and can mark a device you have seen before. It does not detect a compromised one.

1. The app asks the backend for a challenge for one operation.
2. The app creates an assertion over the challenge and the operation's data.
3. The backend checks the assertion and applies its risk policy: allow, ask for a stronger check, limit or refuse.

Require an assertion for wallet activation, issuance, presentation to remote verifiers, signing, recovery, and
after suspicious behaviour such as repeated wrong PINs.

The backend must check that:

* The challenge belongs to this operation, is fresh and was not used before.
* The bundle identifier, Team ID and environment are the production ones, and the app version is allowed.
* The key is registered for this wallet instance, and its counter grows.
* The request belongs to the signed-in user or session, where there is one.
* The hash of the operation's data is the expected one.

| Outcome | Suggested action |
| --- | --- |
| Valid assertion | Continue. |
| No assertion for a high-risk operation | Ask for an update or a stronger check, or refuse. |
| Invalid or reused assertion | Refuse and record a security event. |
| Unsupported device or Apple service unavailable | Apply a documented fallback. |
| Repeated failures | Suspend high-risk operations and send the user to support. |

App Attest does not prove that the operating system is intact. Test it on every supported device and iOS version.

### Hardening Path B: Commercial iOS Protection

Use a commercial product if you need stronger protection of the code and at run time.

* Protect release builds only. Turn on obfuscation of names, strings and control flow, and the detection of
  tampering, re-signing, debuggers, jailbreaks and hooking.
* Protect at least the protocol, attestation, storage and integrity code.
* Connect the product's findings to the risk policy of your backend.
* Keep dSYM and mapping files safe and outside the repository.
* Run all functional, security, accessibility and performance tests on the protected build, the extension and the
  signing SDK included. Check start-up time, battery use and crash reports.
* Do not rely on the product alone. Combine it with App Attest and the other controls in this guide.

### Hardening Path C: Manual RASP Controls

Write your own checks if App Attest is not enough and no product is available. They are easy to bypass, so treat
each result as a weak signal and combine them.

| Control | What to check |
| --- | --- |
| App identity | The bundle identifier at run time. A changed app can fake it, so confirm identity with App Attest. |
| Debugger | The `P_TRACED` flag of the process. |
| Jailbreak and system compromise | Known jailbreak files and app links, writable system folders, unexpected libraries, access outside the sandbox. |
| Simulator | `targetEnvironment(simulator)`, as a check of the release build. |
| Hooking | Injected libraries, signs of Frida or other tools, memory that is writable and executable. |
| Release build | Optimized, without debug menus or test addresses, symbols stripped and dSYM files stored. |

* Spread the checks over the code and obfuscate the values they expect. One visible branch is easy to remove.
* Combine the signals into a risk score and send it to the backend with a server nonce, the app version and the
  operation. The backend refuses reused nonces and treats the signals as hints unless App Attest supports them.
* Treat a hooking or identity finding as high risk for issuance, presentation and signing.
* Collect no more device data than you need, and document the policy so that it can be explained in public.

## What Your Backends Must Provide

**Issuer**

* Signed metadata of the issuer and the authorization server, with production document configurations.
* Signing keys with their certificate chains, and a registration in `issuer_info`.
* Checks of the wallet and key attestations.
* Pushed authorization requests (PAR) and tokens bound to the wallet's key (DPoP).
* Status lists for the documents that can be revoked.
* Rate limits, fraud controls, audit logs, key rotation and incident handling.

**Verifier**

* Signed OpenID4VP requests, an access certificate and a registration certificate.
* An HTTPS redirect address.
* Requests for no more data than needed, with a clear legal name and purpose.
* A policy for the relay risk.

**Wallet Provider**

* Wallet instance and key attestations, after a check of the app and the device.
* Fresh nonces and replay protection.
* Availability that matches issuance, monitoring and abuse controls.

**Signing service**

* A production CSC service, with a registered client and redirect address.
* A timestamp service, if your policy needs one.
* Certificates with revocation addresses over HTTPS.
* A signing policy and audit evidence.

**Trust and status services**

* Signed trusted lists, answers about revoked certificates, and status lists with `exp`.
* High availability: issuance and presentation depend on them.

All services must authorize each request themselves. They must not rely on checks in the app.

## Test Before Release

Test the exported release build on real devices. Cover at least:

| Area | Coverage |
| --- | --- |
| iOS versions | iOS 17 to the current version. iOS 26 or later for the extension. |
| Devices | Several iPhone generations, with Face ID and Touch ID. With and without a passcode and biometrics, as your policy allows. |
| Installation | New install, TestFlight, App Store, update from every version in use, reinstall, restore from a backup. |
| Network | Wi-Fi, mobile data, captive portal, no network, TLS failure, proxy. |
| Languages and accessibility | Every supported language. VoiceOver, Dynamic Type, display zoom, reduced motion, contrast. |
| Permissions | Camera, Bluetooth and Face ID refused, granted later, withdrawn later. |
| Security | Debugger, jailbroken device, simulator, re-signed app, instrumented app, relayed requests. |

Run these cases:

| Area | Case | Expected result |
| --- | --- | --- |
| Start | First start | Trust Mark introduction, then PIN creation. |
| Trust Mark | Introduction and "About EUDI Wallet", also with large text | Your image and text show in full. Both links open your pages. |
| Start | PIN record unreadable, or documents without a PIN | Error with "Try again". No PIN creation. |
| Start | Database file damaged | Alert with "Try again" and "Delete records". Documents and PIN stay. |
| Start | First start after a reinstall | No old PIN, documents or history. |
| PIN | Create and change the PIN | The new PIN works, the old one does not. |
| PIN | A PIN that is easy to guess | Refused. |
| PIN | Three wrong PINs | PIN entry is locked, longer each time. |
| PIN | Close the app or change the date during a lockout | The lockout continues. |
| PIN | Restart the device during a lockout | The lockout starts again in full. |
| Biometrics | Turn on | Asks for the PIN, then Face ID or Touch ID. |
| Biometrics | Turn off | Asks for the PIN or biometrics. |
| Biometrics | Add or remove a face or fingerprint | Biometric unlock fails until it is turned off and on again. |
| Passcode | Device without a passcode | A warning, or no login with `requireDeviceSecure`. |
| Passcode | Remove the passcode after setup | The documents are gone. Test the extension too, before opening the app. |
| Session | 10 and 65 seconds in the background | No login after 10, login after 65. |
| Session | 5 minutes without a touch | Login. Any touch restarts the time. |
| Session | Issuer sign-in under and over 10 minutes | Under: issuance completes. Over: the wallet locks. |
| Session | Signing screens open for 6 and 10 minutes | No lock after 6. Login after 10, once they close. |
| Session | Work finishes after a lock | The wallet stays locked. |
| Screen | Record, mirror or share the screen | A cover over every screen, sheet and alert, signing screens and extension included. |
| Screen | App switcher | The wallet's mark, no content and no keyboard. |
| Screen | Fill a saved password into the issuer's sign-in | Works, although the cover shows during Face ID. |
| Issuance | From the list and with a QR code | The document is stored. |
| Issuance | Open a second offer during the sign-in | The first browser closes. The second offer completes. |
| Issuance | Offer from an issuer that is not configured | Refused. |
| Issuance | Malicious or malformed offer | Refused. |
| Issuance | Transaction code with letters, or without a length from 4 to 6 | Refused. |
| Issuance | Issuer issues only some documents | The success screen names the missing ones. |
| Issuance | Issuer outside the access certificate list | Refused. Nothing is stored. |
| Issuance | Issuer without a valid registration, or outside its scope | "Issuance blocked". Nothing is stored. |
| Deferred issuance | Pending, issued and failed | Pending stays, issued is stored, failed shows "Issuance failed". |
| Deferred issuance | Network failure, 429, expired token | The wallet waits and asks again. |
| Deferred issuance | Untrusted document of an enforced type | Not stored. Shows "Issuance failed". |
| Deferred issuance | Delete the document during a request | It does not come back. |
| Re-issue | By hand and automatic | New copies replace the old ones. |
| Re-issue | Automatic, without a connection | Nothing is re-issued, and no failure is shown. |
| Re-issue | Revoked or suspended document | Refused before the issuer is contacted. |
| Status | Revoked document | Shown as revoked. Not offered anywhere. |
| Status | Suspended document, then valid again | Blocked, then usable. |
| Status | Status list not reachable | The last state stays, with a notice in the details. |
| Status | Expired document | Listed, but not offered. |
| Status | One-time copies used up | Not offered until re-issued. |
| Presentation | Same device and cross device | The verifier gets the data the screen showed, and any data the issuer made always visible. |
| Presentation | Verifier outside the access certificate list | Refused. |
| Presentation | Registration missing, invalid or exceeded | Warning. "Share" waits until the user accepts it. |
| Presentation | More than one document fits | The user can choose. |
| Presentation | Verifier accepts several documents (`multiple: true`) | None is ticked. Only ticked ones are sent. A blocked one is left out. |
| Presentation | Request that names only a document type | The card says "No details requested". The verifier gets only the data the issuer made always visible. |
| Presentation | QES approval and QES request with transaction data | Every entry is shown before "Share", and in the history. |
| Presentation | Transaction data the wallet cannot show in full | Declined. |
| Presentation | Request for the portrait | A notice, and a confirmation before sharing. |
| Presentation | Sending fails, then "Try again" | The verifier gets one answer. |
| Presentation | Sending fails, then back | The verifier gets no second answer. |
| Presentation | Redirect from the verifier | `https` opens in the browser. Anything else does not open. |
| Presentation | Relayed request | The result matches your relay-risk decision. |
| Proximity | QR code and Bluetooth | The reader gets only the selected data. |
| Proximity | Leave the app or lock the phone on the QR screen | The session stops and the screen closes. |
| Proximity | Go back on the request screen | The session stops. A new QR code is needed. |
| Proximity | The reader ends the session | The wallet returns to the screen before. |
| Proximity | Reader without authentication | Warning. "Share" waits until the user accepts it. |
| Proximity | Reader whose authentication fails | "Presentation blocked". Nothing is sent. |
| Proximity | Bluetooth sending fails | Only "Close". It ends the session. |
| Proximity | Relayed engagement, where you can test it | The result matches your relay-risk decision. |
| Document provider | Request from an app and a website | PIN or biometrics before the request and again on "Accept". |
| Document provider | Two documents of the requested type | The user picks one. Only that one is sent. |
| Document provider | Switch off in the wallet | The wallet is not offered. |
| Document provider | Off and on in iOS Settings, wallet closed | The wallet is offered again. |
| Document provider | Delete or revoke a document, or update the app | The offered documents follow. |
| Document provider | Relayed or socially engineered request | The result matches your relay-risk decision. |
| Links | Malformed, unknown or oversized link | No flow starts. |
| Links | Link while the wallet is locked | Opens after login. |
| Links | Link received, then the app is closed by iOS | Does not open at the next start. |
| Links | Second request during a presentation | The first ends. The second opens. |
| Signing | Sign a document | The signed document is correct, and the history shows it. |
| Signing | Cancel, lose the network, let the authorization expire, get a refusal | A clear message and a clean return. |
| Reset | "Reset wallet" | Everything is deleted. The wallet starts as new. |
| Reset | "Reset wallet" while the signing service is open in the browser, then approve there | Nothing opens. The wallet stays as new. |
| Reset | A step of the reset fails | An error with "Try again". |
| Backends | Each backend unavailable | A clear message. No data is lost. |
| Update | Install over the previous release | PIN, documents, history and settings are kept. |
| Integrity | Changed or re-signed app | The backend refuses high-risk operations. |

### Automated Checks

Run both checks in the release pipeline and stop the release on any hit. They need two lists, because a compiler
can split short texts so that a search of the finished app does not find them.

**Patterns to search in the production source.** Save as `source-patterns.txt`, without empty lines:

```text
eudiw.dev
somesecret
eudiw-abca
wallet-client
gist.githubusercontent.com
WALLET_SOLUTION_ID
rqes://oauth/callback
eu.europa.ec.euidi
pidissuerca02
r45_staging
localhost
127.0.0.1
SelfSignedDelegate
serverTrust
.useCredential
```

```bash
git grep -nIF -f source-patterns.txt -- 'Modules/*/Sources/*' \
  ':!Modules/feature-test' ':!Modules/logic-test' \
  Wallet EudiReferenceWalletIDProvider EudiReferenceWallet.xcodeproj EudiWallet.entitlements
```

`somesecret` and `wallet-client` are the test signing client, and `eudiw-abca` is the test issuer client. If you
add certificate pinning, allow `serverTrust` and `.useCredential` in that one file.

**Names and hosts to search in the unpacked app.** Save as `app-patterns.txt`, without empty lines:

```text
eudiw.dev
gist.githubusercontent.com
WALLET_SOLUTION_ID
rqes://oauth/callback
eu.europa.ec.euidi
pidissuerca02
r45_staging
```

```bash
unzip -q EudiWallet.ipa -d unpacked
APP=unpacked/Payload/EudiWallet.app
EXT="$APP/Extensions/EudiReferenceWalletIDProvider.appex"

strings -a "$APP/EudiWallet" "$EXT/EudiReferenceWalletIDProvider" \
  | grep -F -f app-patterns.txt \
  | grep -vxF 'eu.europa.ec.euidi.access.group.probe' \
  | grep -vF 'https://trustedlist.serviceproviders.eudiw.dev/LOTE/json/'
grep -raF -f app-patterns.txt "$APP/Info.plist" "$EXT/Info.plist"
find "$APP" -name '*.der' -not -path '*/OpenID4VP_OpenID4VP.bundle/*'
```

The first two commands must print nothing. The last must print only your own certificates. Three libraries carry test
values or names that no wallet setting uses, so the commands leave them out: five test list addresses, sample
certificates in `OpenID4VP_OpenID4VP.bundle`, and the name `eu.europa.ec.euidi.access.group.probe`. The source check covers the list addresses that the wallet does use.

**Also check that:**

* Both bundles print `PROD` and `RELEASE`; see [Build and check](#build-and-check).
* Bundle identifiers, Team ID and profiles are the production ones for the app and the extension.
* The entitlements of both hold only the expected App Group, Keychain group and document types.
* `clientSecret` in `RQESConfig` is empty.
* `Info.plist` of both bundles has no App Transport Security exception (`NSAppTransportSecurity`).
* Both bundles contain `PrivacyInfo.xcprivacy`.
* The backend requires App Attest or your chosen hardening for high-risk operations.

### Release Evidence

Keep for every release:

* Commit, version, build number, Xcode and Swift versions, and details of the build machine.
* `Package.resolved`, SBOM and dependency scan report.
* Reports of the secret scan, static analysis, SwiftLint, unit tests and UI tests.
* The results of the test table above and of the automated checks.
* The MASVS report, and a penetration test or an assessment of the changes since the last one.
* The relay-risk threat model, the verifier policy for each scenario and the accepted risks.
* The hash of the signed IPA, the entitlements, the Team ID, the signing certificate's fingerprint, and the
  identifiers and expiry dates of the profiles.
* dSYM files, in secure storage.
* The review of the privacy manifests and App Store privacy labels.
* The changelog, and the rollback and incident plan.

## OWASP MASVS Production Alignment

The reference wallet does not claim to comply with [OWASP MASVS](https://mas.owasp.org/MASVS/). Assess your
production build with the [MASTG](https://mas.owasp.org/MASTG/) and keep evidence for each control group.

| Control group | Steps | Evidence to collect |
| --- | --- | --- |
| STORAGE | [Keychain](#keychain), [Database](#swiftdata-store), [Logs](#logging-and-audit), [Screens](#screenshots-screen-recording-and-sensitive-ui) | An inspection of the app's data and the App Group container after each flow. Keychain and file protection classes. Backup contents. No personal data in logs, temporary files, clipboard or screen captures. |
| CRYPTO | [Document keys](#attestation-key-options), [Keychain](#keychain), [RQES](#rqes-configuration) | Algorithms, random values and key storage for each document type. PIN hash settings. Key rotation. No keys or secrets in the app. |
| AUTH | [Authentication](#authentication-and-biometrics), [Lockout](#pin-throttle-and-lockout), [User authentication](#user-authentication-for-walletkit-storage) | Tests of lockout, bypass attempts, biometric changes, session lock and passcode removal. Authorization on every backend. |
| NETWORK | [Network](#network-security) | TLS tests of every service. No trust-all code and no App Transport Security exception. The pinning decision. |
| PLATFORM | [Deep links](#deep-links-and-redirect-uris), [Digital Credentials API](#digital-credentials-api), [Permissions](#entitlements-plist-values-and-permissions) | The threat model of links and the extension. Minimal entitlements and permissions. No embedded web view for sign-in. |
| CODE | [Dependencies](#dependencies), [Automated checks](#automated-checks), [Operate](#release-and-operate) | SBOM and scan reports. No debug code, test values or code loaded at run time. Error messages without sensitive details. A minimum version and a forced update process. |
| RESILIENCE | [Hardening](#step-8-app-hardening), [Signing](#signing) | Tests of integrity, debugger, jailbreak, simulator and hooking signals. Proof that the backend acts on them. |
| PRIVACY | [Presentation](#openid4vp), [Deletion](#data-deletion-and-factory-reset), [Analytics](#analytics-and-telemetry), [Manifests](#entitlements-plist-values-and-permissions) | DPIA and privacy notice. Data minimisation and clear consent. Review of the history's contents. Correct privacy manifests and App Store labels. |

## Release And Operate

Before launch, define:

* **Monitoring.** Dashboards for every backend, and service levels for the issuer, Wallet Provider, QTSP, trusted
  lists and status services. Alerts before a certificate, profile or list anchor expires.
* **Updates.** A tested way to publish an urgent update and to stop a bad one. The app has no check for a minimum
  version, so add one that your backend controls.
* **Rotation.** Who rotates list anchors, signing certificates, issuer keys and pins, and how it is tested.
* **Incidents.** Contacts, a process for vulnerability reports and compromised keys, and message templates for users.
* **Data.** Retention, deletion, backup and restore, and who may read audit logs.
* **Access.** Roles and approvals in App Store Connect and in the pipeline.

Rehearse these incidents:

* An issuer, wallet or list-signing key is compromised.
* The Wallet Provider, QTSP, trusted list or status service is down.
* A production certificate expires.
* A bad release, or wrong document metadata at an issuer.
* App Attest is unavailable, or a hardening check blocks real users.
* Personal data appears in logs or analytics.
* The App Group or Keychain group is wrong after an update.
* A vulnerability report needs a coordinated answer.

User support and help texts must explain, in plain words:

* Why the wallet needs a PIN, the camera and Bluetooth, and whether biometrics are optional.
* What a verifier asks for, and what each warning about a verifier means.
* What a revoked, suspended, expired or failed document means.
* What happens when an integrity check fails.
* How to get access again, delete data and reach support.

## Reference Links

* [EUDI iOS WalletKit](https://github.com/eu-digital-identity-wallet/eudi-lib-ios-wallet-kit)
* [EUDI Architecture and Reference Framework](https://github.com/eu-digital-identity-wallet/eudi-doc-architecture-and-reference-framework)
* [OpenID for Verifiable Presentations](https://openid.net/specs/openid-4-verifiable-presentations-1_0.html)
* [OpenID for Verifiable Credential Issuance](https://openid.net/specs/openid-4-verifiable-credential-issuance-1_0.html)
* [ISO/IEC 18013-5](https://www.iso.org/standard/69084.html)
* [Apple DeviceCheck and App Attest](https://developer.apple.com/documentation/devicecheck)
* [Apple: validating apps that connect to your server](https://developer.apple.com/documentation/devicecheck/validating-apps-that-connect-to-your-server)
* [Apple: identity document provider registration](https://developer.apple.com/documentation/identitydocumentservices/identitydocumentproviderregistrationstore)
* [Apple: identity document provider extension](https://developer.apple.com/documentation/identitydocumentservicesui/identitydocumentprovider)
* [Apple: privacy manifests and required reason APIs](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)
* [Apple: preparing your app for distribution](https://developer.apple.com/documentation/xcode/preparing-your-app-for-distribution)
* [OWASP MASVS](https://mas.owasp.org/MASVS/) and [OWASP MASTG](https://mas.owasp.org/MASTG/)
