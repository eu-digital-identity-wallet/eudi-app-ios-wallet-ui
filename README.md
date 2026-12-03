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
* [Disclaimer](#disclaimer)
* [How to contribute](#how-to-contribute)
* [License](#license)

## Overview

The EUDI Wallet Reference Implementation is built based on the [Architecture Reference Framework](https://github.com/eu-digital-identity-wallet/eudi-doc-architecture-and-reference-framework/blob/main/docs/architecture-and-reference-framework-main.md) and aims to showcase a robust and interoperable platform for digital identification, authentication, and electronic signatures based on common standards across the European Union.
The EUDI Wallet Reference Implementation is based on a modular architecture composed of business-agnostic, reusable components that will evolve in incremental steps and can be reused across multiple projects.

The EUDI Wallet Reference Implementation is the application that allows users to:

1. Obtain, store, and present PID and mDL.
2. Authenticate the verifiers and readers that request their data.
3. Share data on proximity scenarios.
4. Support remote QES and more use cases with the modules included.

The EUDIW project provides an iOS app through this repository. Please refer to the repositories listed in the following sections for more detailed information on how to get started, contribute, and engage with the EUDI Wallet Reference Implementation.
 
## Specifications Employed

The app consumes the EUDI [Wallet Kit](https://github.com/eu-digital-identity-wallet/eudi-lib-ios-wallet-kit) SDK and a list of available libraries to facilitate remote presentation, proximity, and issuing test/demo functionality following the specification of the [ARF](https://github.com/eu-digital-identity-wallet/eudi-doc-architecture-and-reference-framework), including:
 
- OpenID4VP v1 (remote presentation), DCQL
 
- ISO18013-5 (proximity presentation)
 
- ISO/IEC 18013-7 Annex C over the Digital Credentials API (presentation to apps and websites), through the
  Identity Document Provider extension, on iOS 26.0 and later
 
- OpenID4VCI v1 (issuing)
 
- ETSI TS 119 602 trusted lists (LoTE) for trust management — issuer trust, status-list signer
  trust, reader/verifier authentication, and the registration certificates that establish what an
  issuer or verifier is registered to do (see [wiki/CONFIGURATION.md](wiki/CONFIGURATION.md))
 
- Issuer functionality, to support development and testing, one can access an OID4VCI test/demo service for issuing at:

  - [EUDI Issuer](https://issuer.eudiw.dev/)

  - [OpenID4VCI PID and mDL Issuer (python)](https://github.com/eu-digital-identity-wallet/eudi-srv-web-issuing-eudiw-py)
 
  - [OpenID4VCI PID and mDL Issuer (kotlin)](https://github.com/eu-digital-identity-wallet/eudi-srv-pid-issuer)
 
Relying Party functionality:
 
To support development and testing, one can access a test/demo service for remote presentation at:

  - [EUDI Verifier](https://verifier.eudiw.dev) 

  - [Web verifier source](https://github.com/eu-digital-identity-wallet/eudi-web-verifier)

  - [Verifier restful backend service source](https://github.com/eu-digital-identity-wallet/eudi-srv-web-verifier-endpoint-23220-4-kt)
 
To support proximity, the EUDI Verifier App is available [here](https://github.com/eu-digital-identity-wallet/eudi-app-multiplatform-verifier-ui) and can request PID and mDL. It sends no reader authentication, so the wallet shows the warning that the requester's identity could not be verified and names it "Verifier".

The issuer and the verifier service are authenticated against the EUDIW development trusted lists
(LoTE) named in `WalletKitConfig`, as is a proximity reader that sends reader authentication. The
certificates in [`Wallet/Certificate`](Wallet/Certificate) are a fallback for the signers of issued
documents and status lists only; reader, verifier, issuer-metadata and registration-certificate
checks have no fallback. `pidissuerca02_eu` also anchors the signer of the development trusted lists
(`loteSignerTrustAnchors`; see [wiki/CONFIGURATION.md](wiki/CONFIGURATION.md)).

## Important things to know

The main purpose of the reference implementation is to showcase the ecosystem and act as a technical example of how to integrate and use all of the available components.

If you're planning to use this application in production, we recommend reviewing the following steps:
- Configure the application properly by following the guide [here](wiki/CONFIGURATION.md)
- Follow the production go-live guide [here](wiki/GO_LIVE.md) before creating a release candidate.
- Review the go-live guide's out-of-scope section [here](wiki/GO_LIVE.md#out-of-scope) and design the required Member State onboarding, enrollment, and operational processes around the app.
- Check that the PIN storage configuration matches your security requirements, or provide your own by following [Pin Storage Configuration](wiki/CONFIGURATION.md#pin-storage-configuration).
- Assess the application against OWASP MASVS before release; the reference implementation does not
  claim compliance. The go-live guide's
  [MASVS section](wiki/GO_LIVE.md#owasp-masvs-production-alignment) lists the controls to evidence
  and the work they leave to you:
    - [OWASP MASVS](https://mas.owasp.org/MASVS/)
- Issuers and verifiers are trusted on two independent layers: an access certificate proves who
  they are, and a registration certificate establishes what they are registered to do. Issuance
  always requires the first: an issuer whose signed metadata cannot be authenticated is refused and
  nothing is stored. The second is governed by "Check Registration Certificates" in the app's
  Settings, which is off by default and takes effect after the app restarts; while it is off, no
  registration is checked. With it on, an
  issuer that is not registered for the document it offers is refused as well, and on presentation
  the registration is shown to the user and a request beyond its scope requires explicit
  acknowledgement before sharing. Whatever that setting, a proximity reader that sends no reader
  authentication is shown with a warning, and sharing waits for the same acknowledgement; a proximity
  reader whose authentication fails, and a remote verifier that does not authenticate, are refused. See
  [wiki/GO_LIVE.md](wiki/GO_LIVE.md#registration-certificates-the-second-trust-layer) for the
  production requirements this places on your backends.

Do not treat `Release Dev` or `Release Demo` as production-ready artifacts. They use demo services,
demo/development trust anchors, and reference-implementation defaults that an implementer must
replace before launch.

## How to use the application

### Minimum device requirements

- Any device that supports iOS 17.0
- Presentation to apps and websites through the Digital Credentials API needs iOS 26.0 or later. To stop apps and
  websites from requesting the wallet's documents, turn off "Allow document requests from apps and websites
  (DC API)" in the wallet's Settings. Re-enabling the wallet as a document provider in iOS Settings refreshes its
  registrations while the wallet is closed. The in-wallet setting still controls whether documents are offered.

### Prerequisites

To complete the flows described below, you must build and run the iOS application with Xcode. If your organization provides a TestFlight, App Store, or MDM-distributed iOS build, install that approved build instead.

You will also need to download the EUDI Verifier app. More information can be found [here](https://github.com/eu-digital-identity-wallet/eudi-app-multiplatform-verifier-ui)

### App launch

1. Launch the application
2. You will be presented with a welcome screen where you will be asked to create a PIN for future logins.
   A PIN that is easy to guess, such as 111111, 123456 or 123123, is refused. On a device without a passcode
   the PIN screen shows a warning, and the login screen repeats it at each login.
   Later launches ask for that PIN, or for Face ID or Touch ID if you turned it on in Settings ("Authenticate
   with biometrics" asks for your PIN, then for Face ID or Touch ID; turning it off asks for your PIN, Face ID or
   Touch ID). The wallet asks again after a minute in the background (ten minutes during an issuance, a
   presentation or a signing) or five minutes without use. If the
   wallet cannot read its PIN record (for example while the device is locked), or holds documents but
   has no PIN, start-up stops on an error with "Try again"; it never offers to create a new PIN over
   existing documents.
3. To start again from scratch, use "Reset wallet" in Settings. After a confirmation and your PIN, Face ID or
   Touch ID, it deletes your documents and their keys, your transaction history, your PIN, settings and logs,
   and the wallet starts again as on first use.

### Issuance flow (Scoped - Wallet initiated)

1. Navigate to the "Dashboard" screen, go to the "Documents" tab, and tap on the "+" icon (top-right of the screen). Select "Choose from list". A new wallet opens the Dashboard after you set up your PIN. With `forcePidActivation` returning `true` in `ConfigLogicImpl` (off by default), a wallet without documents opens this screen instead, after you set up or enter your PIN.
2. Select "PID".
3. In the issuer's sign-in, choose "Country Selection", then "FormEU", and tap "Submit".
4. Fill in the form. Any data will suffice, but selecting a birth date older than 18 years is recommended, as it is required for certain app functionalities (e.g., RQES).
5. After submission, a success screen will appear. Tap "Done".
6. You will be returned to the "Documents" tab of the "Dashboard" screen. If the document list opened by itself after your PIN (see step 1), you will land on the "Home" tab instead. The flow is now complete.

### Issuance flow (Credential Offer - Issuer-initiated)

1. Go to the "Dashboard" screen, navigate to the "Documents" tab, and tap the "+" icon (top-right of the screen). Select "Scan QR".
2. Scan the QR code from the issuer's website [EUDI Issuer](https://issuer.eudiw.dev/credential_offer). Use the
   issuer of your build variant (Demo: issuer.eudiw.dev or issuer-backend.eudiw.dev; Dev: ec.dev.issuer.eudiw.dev or
   dev.issuer-backend.eudiw.dev); an offer from any other issuer is refused. On the dev issuer's page keep
   "By value" under "Credential Offer": its offers passed by address ("By reference") come from another host
   (backend.dev.issuer.eudiw.dev), which the wallet refuses.
3. Review the documents included in the credential offer and tap "Issue".
4. In the issuer's sign-in, select "Country Selection", then "FormEU", and tap "Submit".
5. Fill in the form. Any data will suffice, but selecting a birth date over 18 is recommended, as it is required for certain app functionalities (e.g., RQES).
6. After submission, a success screen will appear. If the issuer issued only some of the offered documents, it
   names the ones that were not added to your wallet. Tap "Done".
7. You will be redirected back to the "Documents" tab within the "Dashboard" screen. The flow is now complete.
   An offer from an issuer the wallet is not set up to use is refused before the wallet contacts that issuer; an
   offer passed by address is fetched only from a configured issuer's site.

Opening another offer while the issuer's sign-in is open closes the first browser and shows the new offer.

With "Check Registration Certificates" enabled in Settings, both issuance flows require the provider
to be registered for what it offers. If its registration certificate is missing, cannot be
validated, or does not cover the offered document, the flow stops on an "Issuance blocked" alert
and nothing is added to the Wallet. With the setting off, its default, no registration is checked.
A change to the setting applies after the app restarts, for issuance and presentation alike.

To delete a document, navigate to the 'Documents' tab within the 'Dashboard' screen, tap on the document you wish to remove, then tap 'Remove from wallet' on its 'Details' screen and confirm with 'Remove'.

### Presentation (Online authentication/Same device) flow

1. Go to the browser application on your device and enter "https://verifier.eudiw.dev"
2. Expand the Person Identification Data (PID) card and select:
    1. "Attributes by" -> "Specific attributes".
    2. "Format" -> Choose the format of your choice.
3. Tap "Next", then select "Select Attributes".
4. Choose the fields you want to request from the Wallet (e.g., "Family Name" and "Given Name").
5. Review your presentation request, tap "Next", and then select "Open with your Wallet".
6. When prompted to open the wallet app, tap "Open". If the wallet is locked, for example after a minute in the
   background while you were in the browser, it first asks for your PIN, or for Face ID or Touch ID if you
   turned it on, and shows the request after that.
7. You will be redirected to the app's "Request" screen, which shows the attributes the Verifier
   requested. These are disclosed as requested; this flow has no per-attribute selection. If the
   request can be satisfied in more than one way, choose the option you prefer. If the Verifier accepts
   more than one document of a kind and you hold several, tick "Share this document" on each one you
   want to share. None of them is ticked at first, and "Share" stays disabled until each such kind has
   one ticked; a document that is always shared shows a ticked checkbox you cannot change.
   The screen also shows who is asking. With "Check Registration Certificates" enabled in Settings
   that identity comes from the Verifier's registration certificate, and if that certificate is
   missing or cannot be validated, or if the request reaches beyond what the Verifier registered
   for, a warning appears and "Share" stays disabled until you acknowledge it. With the setting off
   — its default — no registration is evaluated and the Verifier is named by its access certificate.
   If the request includes your portrait, a notice says that it can be used as biometric data.
8. Tap "Share". If a document you share includes your portrait, confirm that you want to share it.
9. Enter the PIN you set up during the initial steps, or use Face ID or Touch ID if you turned it on
   in Settings. If the biometric check fails, enter the PIN.
   If sending fails, tap "Try again" to resend the same response, or go back to the request.
10. Upon successful submission, tap "Done".
11. If the Verifier supplied an HTTPS redirect, the wallet opens it in your browser. Check the
    result there, then return to the wallet.

### Proximity flow

1. Log in to the EUDI Wallet app.
2. You will be on the "Home" tab of the "Dashboard" screen.
3. Tap the "Authenticate" button on the first informative card. A modal with two options will appear.
4. Select "In person".
5. You will be prompted to enable Bluetooth (if it is not already enabled) and grant the necessary permissions for the app to use it (if you have not already done so).
6. The Verifier scans the presented QR code. The code works only while the app stays in front: leaving the app or
   locking the phone stops the session and closes the screen. Start again from step 3, after logging in if the
   wallet has locked meanwhile.
7. The app's "Request" screen will load. Here, you can select or deselect which attributes to share
   with the Verifier. You must select at least one attribute to proceed. If the request can be satisfied
   in more than one way, choose the option you prefer, as in the remote flow. As in the remote flow, and
   subject to the same setting, a reader whose registration certificate cannot be validated raises a
   warning that keeps "Share" disabled until you acknowledge it. A reader that sends no reader
   authentication is shown with a generic name (unless a verified registration certificate names it)
   and the warning that its identity could not be verified, which keeps "Share" disabled the same way,
   whatever the setting. A reader whose authentication fails is refused: the wallet says the presentation
   was blocked and sends nothing. If the reader ends the Bluetooth session before you
   answer, the wallet stops the presentation and returns to the screen you started from. As in the
   remote flow, a request for your portrait shows the biometric-data notice.
8. Tap "Share". While your portrait is selected, confirm that you want to share it.
9. Enter the PIN you set up during the initial steps, or use Face ID or Touch ID if you turned it on
   in Settings. If the biometric check fails, enter the PIN.
   If the wallet reports a Bluetooth send failure, close the error to end the session and
   return to the screen you started from. Start a new presentation to share again.
10. Upon successful authentication, tap "Done".
11. The Verifier will receive the data you chose to share.
12. You will return to the "Home" tab of the "Dashboard" screen. The flow is now complete.

## How to build - Quick start guide

[This document](wiki/HOW_TO_BUILD.md) describes how you can build the application and run it against the issuing and verification services, remote or local.

## Application configuration

You can find instructions on how to configure the application [here](wiki/CONFIGURATION.md)

## Production go-live guide

Member State teams, wallet providers, and integrators preparing a live deployment should follow the
production go-live guide [here](wiki/GO_LIVE.md). It explains how to create a production scheme and
configuration, replace demo endpoints and trust anchors, configure WalletKit and RQES, harden the
iOS app, align with OWASP MASVS, and collect release/security evidence.

## Release automation

Fastlane lane reference is generated in [fastlane/README.md](fastlane/README.md). Human-maintained
usage notes, required environment variables, and release-lane cautions are documented in
[fastlane/USAGE.md](fastlane/USAGE.md).

## Package structure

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

## Disclaimer

The released software is an initial development release version: 
-  The initial development release is an early endeavor reflecting the efforts of a short time-boxed period, and by no means can it be considered the final product.  
-  The initial development release may be changed substantially over time and might introduce new features, but also may change or remove existing ones, potentially breaking compatibility with your existing code.
-  The initial development release is limited in functional scope.
-  The initial development release may contain errors or design flaws and other problems that could cause system or other failures and data loss.
-  The initial development release has reduced security, privacy, availability, and reliability standards relative to future releases. This could make the software slower, less reliable, or more vulnerable to attacks than mature software.
-  The initial development release is not yet comprehensively documented. 
-  Users of the software must perform sufficient engineering and additional testing to properly evaluate their application and determine whether any of the open-sourced components are suitable for use in that application.
-  We strongly recommend not putting this version of the software into production use.
-  Only the latest version of the software will be supported.
-  This project is tested with BrowserStack.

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
