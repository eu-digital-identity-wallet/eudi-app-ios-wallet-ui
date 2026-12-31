# EUDI iOS Wallet reference application

[![License: EUPL 1.2](https://img.shields.io/badge/License-EUPL%201.2-blue.svg)](https://joinup.ec.europa.eu/software/page/eupl)
[![Swift](https://img.shields.io/badge/Swift-6.2-F05138.svg?logo=swift)](https://swift.org)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-enabled-007AFF.svg?logo=swift)](https://developer.apple.com/xcode/swiftui/)
[![iOS](https://img.shields.io/badge/iOS-17%2B-000000.svg?logo=apple)](https://developer.apple.com/ios/)
[![SonarCloud](https://img.shields.io/badge/SonarCloud-enabled-F3702A.svg?logo=sonarcloud)](https://sonarcloud.io)

:heavy_exclamation_mark: **Important!** Before you proceed, please read
the [EUDI Wallet Reference Implementation project description](https://github.com/eu-digital-identity-wallet/.github/blob/main/profile/reference-implementation.md)

----

## Table of contents

* [Overview](#overview)
* [Specifications Employed](#specifications-employed)
* [Important things to know](#important-things-to-know)
* [How to use the application](#how-to-use-the-application)
* [How to build - Quick start guide](#how-to-build---quick-start-guide)
* [Application configuration](#application-configuration)
* [Production go-live guide](#production-go-live-guide)
* [Release automation](#release-automation)
* [Package structure](#package-structure)
* [Demo videos](#demo-videos)
* [How to contribute](#how-to-contribute)
* [License](#license)

## Overview

The EUDI Wallet Reference Implementation follows the [Architecture and Reference Framework](https://github.com/eu-digital-identity-wallet/eudi-doc-architecture-and-reference-framework/blob/main/docs/index.md) (ARF). It shows an interoperable platform for digital identification, authentication and electronic signatures, based on common standards across the European Union. It is built from reusable modules.

With this iOS app a user can:

1. Obtain, store and present a PID, an mDL and other documents.
2. Share data online with websites and apps, and in person over Bluetooth.
3. See who asks for the data and what they are registered for.
4. Sign documents with a remote qualified electronic signature (QES).

## Specifications Employed

The app uses the EUDI [Wallet Kit](https://github.com/eu-digital-identity-wallet/eudi-lib-ios-wallet-kit) and other EUDI libraries. It supports:

- OpenID4VCI v1 (issuance)
- OpenID4VP v1 with DCQL (online presentation)
- ISO/IEC 18013-5 (proximity presentation)
- ISO/IEC 18013-7 Annex C over the Digital Credentials API (presentation to apps and websites), on iOS 26.0 and later
- ETSI TS 119 602 trusted lists (trust in issuers, verifiers, status lists and registration certificates)

You can test with these services:

- Issuers: [EUDI Issuer](https://issuer.eudiw.dev/), with the source of the [Python](https://github.com/eu-digital-identity-wallet/eudi-srv-web-issuing-eudiw-py) and [Kotlin](https://github.com/eu-digital-identity-wallet/eudi-srv-pid-issuer) issuers
- Online verifier: [EUDI Verifier](https://verifier.eudiw.dev), with the source of its [website](https://github.com/eu-digital-identity-wallet/eudi-web-verifier) and [backend](https://github.com/eu-digital-identity-wallet/eudi-srv-web-verifier-endpoint-23220-4-kt)
- Proximity verifier: the [EUDI Verifier app](https://github.com/eu-digital-identity-wallet/eudi-app-multiplatform-verifier-ui)

## Important things to know

This app is a reference implementation. It shows how to use the EUDI libraries together, and it is not ready for production.

Only the latest version of the software is supported. This project is tested with BrowserStack.

Do not publish `Release Dev` or `Release Demo`. They use test services, test certificates and settings chosen for development. Before you use the app in production:

- Follow the [go-live guide](wiki/GO_LIVE.md). It lists everything to replace, decide and test.
- Read what is [out of scope](wiki/GO_LIVE.md#out-of-scope), such as enrolment and identity proofing.
- Set your own values with the [configuration guide](wiki/CONFIGURATION.md), including the [PIN storage](wiki/CONFIGURATION.md#pin-storage) if you need another one.
- Assess the app against [OWASP MASVS](https://mas.owasp.org/MASVS/). The reference implementation does not claim compliance; see the guide's [MASVS section](wiki/GO_LIVE.md#owasp-masvs-production-alignment).

The wallet checks issuers and verifiers in two steps. An access certificate proves who they are. A registration certificate says what they are registered to do. The second check is off by default. You turn it on with "Check Registration Certificates" in Settings; restart the app after the change. See [Registration Certificates](wiki/GO_LIVE.md#registration-certificates-the-second-trust-layer).

## How to use the application

### Minimum device requirements

- An iPhone with iOS 17.0 or later
- iOS 26.0 or later to offer documents to apps and websites
- Bluetooth for the proximity flow, and the camera to scan QR codes. The simulator has neither.

### Prerequisites

Build and run the app with Xcode ([How to build](wiki/HOW_TO_BUILD.md)), or install the build your organization provides. For the proximity flow you also need a second device with the [EUDI Verifier app](https://github.com/eu-digital-identity-wallet/eudi-app-multiplatform-verifier-ui).

### App launch

1. Launch the app.
2. Read the introduction of the EUDI Wallet Trust Mark and tap "Continue".
3. Type a six-digit PIN and confirm it. A PIN that is easy to guess is refused.
4. Tap "Go to home".

The next time, log in with the PIN. To use Face ID or Touch ID, turn on "Authenticate with biometrics" in Settings. The wallet asks for the login again after one minute in the background or five minutes without use.

### Issuance flow (Scoped - Wallet initiated)

1. Open the "Documents" tab, tap "+" and select "Choose from list".
2. Select a PID.
3. On the issuer's page, choose "Country Selection", then "FormEU", and tap "Submit".
4. Fill in the form with any data. Use a birth date more than 18 years ago; the test signing service needs it.
5. On the success screen, tap "Done".

### Issuance flow (Credential Offer - Issuer-initiated)

1. On another device, open the issuer's [credential offer page](https://issuer.eudiw.dev/credential_offer), choose the documents and create the QR code. A `Dev` build needs the [dev issuer](https://ec.dev.issuer.eudiw.dev/credential_offer); keep "By value" selected there.
2. In the wallet, open the "Documents" tab, tap "+" and select "Scan QR".
3. Scan the QR code, check the offered documents and tap "Issue".
4. Continue on the issuer's page as in the flow above.
5. On the success screen, tap "Done".

The wallet accepts offers only from the issuers in its configuration.

A document can come in several copies. A copy for one-time use is shared only once, so that two verifiers cannot link their data by it. The "Documents" tab and the document's details show how many copies are left; to hide the number, turn off "Batch issuance counter" in Settings. [Batches and re-issue](wiki/CONFIGURATION.md#batches-and-re-issue) describes how many are issued and when the wallet asks for new ones.

### Presentation (Online authentication/Same device) flow

1. In the browser of the same device, open <https://verifier.eudiw.dev>.
2. Expand the Person Identification Data (PID) card. Choose "Specific attributes" and a format, and tap "Next".
3. Choose "Select Attributes", pick the attributes and tap "Next".
4. Tap "Open with your Wallet", then "Open". Log in if the wallet asks for it.
5. Check who asks and which data they want. If there is a choice of documents, make it.
6. Tap "Share" and enter your PIN, or use Face ID or Touch ID.
7. Tap "Done". The browser opens again with the result.

To decline, go back instead. The verifier is told that you declined.

To use the wallet with a website on another device, tap "Authenticate" on the "Home" tab, select "Online" and scan the QR code of the website.

### Offering documents to apps and websites

Apps and websites can ask for a document through iOS (Digital Credentials API) on iOS 26.0 and later. This works for documents in mdoc format.

1. Add a PID or an mDL in mdoc format to the wallet.
2. Open a website that uses the Digital Credentials API and start its request.
3. If iOS asks which app to use, select EUDI Wallet.
4. Enter your PIN, or use Face ID or Touch ID.
5. Check the request, accept the warning and tap "Accept". Confirm with your PIN, Face ID or Touch ID.

To stop these requests, turn off "Allow document requests from apps and websites (DC API)" in Settings.

### Proximity flow

1. On the "Home" tab, tap "Authenticate" and select "In person". Allow Bluetooth if iOS asks for it.
2. Scan the QR code with the verifier app. Keep the wallet open meanwhile; the code stops working when you leave the app.
3. Choose the attributes you want to share.
4. Accept the warning. The EUDI Verifier app sends no certificate, so the wallet cannot verify who asks.
5. Tap "Share" and enter your PIN, or use Face ID or Touch ID.
6. Tap "Done". The verifier app shows the data.

### Signing a document

You need a PID of a person older than 18 in the wallet. The test signing service asks for it.

1. On the "Home" tab, tap "Sign document".
2. Tap "Select document" and choose a PDF file.
3. Choose the signing service and continue. Sign in on its page and return to the wallet.
4. Choose a certificate and approve the signature.
5. View or share the signed document.

### Removing a document and resetting the wallet

- To remove a document, open it in the "Documents" tab, tap "Remove from wallet" and confirm with "Remove". Its entries in the history stay.
- To start again, tap "Reset wallet" in Settings and confirm. It deletes your documents, history, PIN and settings.

### Warnings you may see

| Message | Meaning |
| --- | --- |
| "Issuance blocked" | The wallet could not verify the issuer, or the issuer is not registered for this document. Nothing is stored. |
| "Issuance failed" | The document could not be issued. If it stays in the list, you can delete it. |
| "Presentation blocked" | The wallet could not verify the verifier. Nothing is sent. |
| "The identity of this relying party could not be verified." | The verifier sent no certificate that proves who it is. Share only if you trust it. |
| "The information registered about the entity could not be obtained." | The verifier's registration is missing or not valid. |
| "Not registered data" | The verifier asks for data that it is not registered for. |
| "Share your portrait?" | The verifier asks for your picture, which can be used as biometric data. |
| "This device has no passcode." | Set a passcode in the device settings to protect the wallet better. |

When a warning shows on a request, "Share" works only after you accept the risk.

## How to build - Quick start guide

1. Install the Xcode version that [HOW_TO_BUILD.md](wiki/HOW_TO_BUILD.md#setup) names.
2. Clone the repository and open the project:

   ```bash
   git clone https://github.com/eu-digital-identity-wallet/eudi-app-ios-wallet-ui.git
   cd eudi-app-ios-wallet-ui
   open EudiReferenceWallet.xcodeproj
   ```

3. Wait until Xcode has resolved the packages. The first time takes several minutes.
4. Select the scheme "EUDI Wallet Dev" and a simulator, and press Run.
5. On the first build, Xcode asks you to trust the macro of the package `SwiftCopyableMacro`. Click the error, select *Trust & Enable* and press Run again.

[HOW_TO_BUILD.md](wiki/HOW_TO_BUILD.md) also describes how to run the app on a device, run the tests and use local services.

## Application configuration

[CONFIGURATION.md](wiki/CONFIGURATION.md) describes every setting. [THEMING.md](wiki/THEMING.md) describes how to change the look of the app.

## Production go-live guide

[GO_LIVE.md](wiki/GO_LIVE.md) is for teams that prepare a production wallet. It covers the production build, trust, issuers, signing, data protection, app hardening, tests and operation.

## Release automation

[fastlane/USAGE.md](fastlane/USAGE.md) describes the Fastlane lanes, their variables and what to watch for. The list of lanes in [fastlane/README.md](fastlane/README.md) is generated.

## Package structure

| Module or target | Contains |
| --- | --- |
| `Wallet` | The app target: entry point, `Wallet.plist`, build configuration files, icons and certificates. |
| `EudiReferenceWalletIDProvider` | The extension that answers requests from apps and websites. |
| `logic-core` | WalletKit: issuers, trust, issuance, presentation, status checks and transaction history. |
| `logic-business` | Build variant, signing configuration, Keychain and preferences. |
| `logic-authentication` | PIN, biometrics, lockout, session lock and wallet reset. |
| `logic-storage` | The SwiftData database. |
| `logic-api` | The network session and the Wallet Provider's API. |
| `logic-analytics` | The connection point for an analytics SDK. |
| `logic-resources` | Texts, colors, fonts and images. |
| `logic-ui` | Shared SwiftUI components, navigation, deep links and the screen cover. |
| `logic-assembly` | Dependency injection, the session lock's connection to the app and the rule for incoming links. |
| `feature-common` | Shared screens: PIN, biometrics, QR scanner, request and success. |
| `feature-startup`, `feature-dashboard`, `feature-issuance`, `feature-presentation`, `feature-proximity` | One user flow each. |
| `logic-test`, `feature-test` | Test helpers. They are not part of the app. |

Each arrow points from a module to a module that depends on it. Dotted arrows are test-only
dependencies.

```mermaid
graph TD;

  logic-resources --> logic-business
  logic-resources --> logic-storage
  logic-resources --> logic-core
  logic-resources --> logic-ui
  logic-resources --> logic-authentication

  logic-business --> logic-analytics
  logic-business --> logic-api
  logic-business --> logic-storage
  logic-business --> logic-core
  logic-business --> logic-ui
  logic-business --> logic-authentication

  logic-analytics --> logic-api
  logic-analytics --> logic-ui
  logic-analytics --> logic-authentication

  logic-api --> logic-core
  logic-storage --> logic-core

  logic-core --> logic-ui
  logic-core --> logic-authentication

  logic-core --> feature-common
  logic-business --> feature-common
  logic-analytics --> feature-common
  logic-ui --> feature-common
  logic-api --> feature-common
  logic-authentication --> feature-common

  feature-common --> feature-startup
  feature-common --> feature-dashboard
  feature-common --> feature-presentation
  feature-common --> feature-issuance
  feature-common --> feature-proximity

  feature-common --> logic-assembly
  feature-startup --> logic-assembly
  feature-dashboard --> logic-assembly
  feature-presentation --> logic-assembly
  feature-issuance --> logic-assembly
  feature-proximity --> logic-assembly

  logic-assembly --> app

  logic-assembly --> EudiReferenceWalletIDProvider
  feature-common --> EudiReferenceWalletIDProvider
  feature-presentation --> EudiReferenceWalletIDProvider
  logic-core --> EudiReferenceWalletIDProvider
  logic-business --> EudiReferenceWalletIDProvider
  logic-ui --> EudiReferenceWalletIDProvider

  logic-test --> feature-test
  logic-core --> feature-test
  logic-business --> feature-test
  logic-ui --> feature-test
  logic-api --> feature-test
  logic-analytics --> feature-test
  logic-authentication --> feature-test

  logic-test -.-> logic-business
  logic-test -.-> logic-api
  logic-test -.-> logic-core
  logic-test -.-> logic-ui
  logic-test -.-> logic-authentication
  logic-test -.-> logic-storage

  feature-test -.-> feature-common
  feature-test -.-> feature-startup
  feature-test -.-> feature-dashboard
  feature-test -.-> feature-presentation
  feature-test -.-> feature-issuance
  feature-test -.-> feature-proximity
  logic-test -.-> logic-assembly

```

## Demo videos

Issuance

[Issuance](https://github.com/user-attachments/assets/3c7d29fe-27b9-409c-b470-07bce1537e75)

Presentation

[Presentation](https://github.com/user-attachments/assets/e23fc563-5650-4a83-a05b-53a54f6dd209)

Proximity

[Proximity](https://github.com/user-attachments/assets/d60c57bb-809a-437b-a76f-3c6c20e0bd16)

## How to contribute

We welcome contributions to this project. To ensure that the process is smooth for everyone
involved, follow the guidelines found in [CONTRIBUTING.md](CONTRIBUTING.md).

## License

### License details

Copyright (c) 2026 European Commission

Licensed under the EUPL, Version 1.2 or - as soon they will be approved by the European
Commission - subsequent versions of the EUPL (the "Licence"); You may not use this work
except in compliance with the Licence.

You may obtain a copy of the Licence at:
https://joinup.ec.europa.eu/software/page/eupl

Unless required by applicable law or agreed to in writing, software distributed under 
the Licence is distributed on an "AS IS" basis, WITHOUT WARRANTIES OR CONDITIONS OF 
ANY KIND, either express or implied. See the Licence for the specific language 
governing permissions and limitations under the Licence.
