# Building the Reference apps to interact with issuing and verifying services.

## Table of contents

* [Setup](#setup)
* [Schemes and configurations](#schemes-and-configurations)
* [Build commands](#build-commands)
* [Tests, mocks and lint](#tests-mocks-and-lint)
* [Running against services](#running-against-services)
  * [Running with remote services](#running-with-remote-services)
  * [Running with local services](#running-with-local-services)
  * [How to work with self-signed certificates on iOS](#how-to-work-with-self-signed-certificates-on-ios)
* [Document Provider extension configuration](#document-provider-extension-configuration)
* [Production note](#production-note)

## Setup

| Component | Requirement |
| --- | --- |
| Xcode | 27.3 or newer. An older version does not build the project. |
| Swift toolchain | 6.4, part of Xcode 27.3 |
| Swift language mode | Swift 6 for the app, the extension and the packages |
| App (`EudiWallet`) deployment target | iOS 17.0 |
| Extension (`EudiReferenceWalletIDProvider`) deployment target | iOS 26.0 |

Clone the [repository](https://github.com/eu-digital-identity-wallet/eudi-app-ios-wallet-ui) and open
`EudiReferenceWallet.xcodeproj`. Let Swift Package Manager finish resolving the packages before you build; the
first time takes several minutes. From the command line, use
`xcodebuild -resolvePackageDependencies -project EudiReferenceWallet.xcodeproj`. If it fails, select
*File ▸ Packages ▸ Reset Package Caches* in Xcode and try again.

To run the app on the simulator, select a scheme and press Run. On the first build, Xcode asks you to trust the macro of the package `SwiftCopyableMacro`.
Click the error, select *Trust & Enable* and press Run again.

To run it on a device, use your own signing. The app and the extension are signed manually with the reference
team's identities and profiles. In the Signing & Capabilities tab of both targets, set your own team, signing
certificate and provisioning profile. Keep the two targets aligned, as
[Digital Credentials API](CONFIGURATION.md#digital-credentials-api) describes.

## Schemes and configurations

| Scheme | Services | Run and test | Archive |
| --- | --- | --- | --- |
| `EUDI Wallet Dev` | Development, based on the latest main branch | `Debug Dev` | `Release Dev` |
| `EUDI Wallet Demo` | Latest stable environment | `Debug Demo` | `Release Demo` |

The values of the four configurations are in the `.xcconfig` files in `Wallet/Config`.

Do not ship `Release Dev` or `Release Demo`. For production, create your own scheme and configurations as in
[Step 1](GO_LIVE.md#step-1-create-the-production-build) of the go-live guide.

## Build commands

The `generic/platform=iOS` commands below build for a device, so they sign both targets with the
project's manual signing settings. They succeed only once those settings name your own team and
profiles; for a compile-only check, add `CODE_SIGNING_ALLOWED=NO`. On a host where nobody has trusted the
package macro (`SwiftCopyableMacro`) in Xcode, such as a fresh CI runner, also add
`-skipPackagePluginValidation -skipMacroValidation`, as the fastlane lanes do.

Build the Dev scheme:

```bash
xcodebuild \
  -project EudiReferenceWallet.xcodeproj \
  -scheme "EUDI Wallet Dev" \
  -configuration "Debug Dev" \
  -destination "generic/platform=iOS" \
  clean build
```

Build for the simulator (Apple-silicon hosts — note the pinned architecture). Replace the simulator
name with one that `xcrun simctl list devices available` lists:

```bash
xcodebuild \
  -project EudiReferenceWallet.xcodeproj \
  -scheme "EUDI Wallet Dev" \
  -configuration "Debug Dev" \
  -destination "platform=iOS Simulator,name=iPhone 17 Pro" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
  clean build
```

Build the Demo release configuration:

```bash
xcodebuild \
  -project EudiReferenceWallet.xcodeproj \
  -scheme "EUDI Wallet Demo" \
  -configuration "Release Demo" \
  -destination "generic/platform=iOS" \
  clean build
```

The commands to archive and export a production build are in the
[go-live guide](GO_LIVE.md#build-and-check).

The Fastlane lanes for CI builds and releases are described in [fastlane/USAGE.md](../fastlane/USAGE.md).

## Tests, mocks and lint

Both schemes run the unit tests of all modules through the test plan `EudiWallet.xctestplan`. In Xcode, press
⌘U. From the command line:

```bash
xcodebuild \
  -project EudiReferenceWallet.xcodeproj \
  -scheme "EUDI Wallet Dev" \
  -destination "platform=iOS Simulator,name=iPhone 17 Pro" \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES \
  test
```

To run the tests of one module, add for example `-only-testing:feature-dashboard-tests`.

The mocks are generated with [Cuckoo](https://github.com/Brightify/Cuckoo) and are part of the repository, in the
`GeneratedMocks.swift` of each module's tests. Generate them again after you change a protocol that has a mock, or an
import in its file:

```bash
cd MockGeneration
./cuckoonator --configuration "$PWD/CuckooConfig.toml"
```

A build phase of the app runs [SwiftLint](https://github.com/realm/SwiftLint) with the rules in `.swiftlint.yml`. It
corrects what it can and reports the rest as warnings. Without SwiftLint the build goes on with a warning; install it
with `brew install swiftlint`.

## Running against services

### Running with remote services

The app is configured to the build type (debug/release) and variant (dev/demo) by the four
`.xcconfig` files in `Wallet/Config`; you don't need to change anything unless you want to. Each file
sets `BUILD_TYPE` and `BUILD_VARIANT`:

| File | `BUILD_TYPE` | `BUILD_VARIANT` |
| --- | --- | --- |
| `WalletDev.xcconfig` | `DEBUG` | `DEV` |
| `WalletDevRelease.xcconfig` | `RELEASE` | `DEV` |
| `WalletDemo.xcconfig` | `DEBUG` | `DEMO` |
| `WalletDemoRelease.xcconfig` | `RELEASE` | `DEMO` |

`Wallet/Wallet.plist` passes both values to the app, and `ConfigLogic` reads them as `appBuildType` and
`appBuildVariant`. The variant selects the issuers, the Wallet Provider and the signing service. The extension
has no `.xcconfig` file and always uses the `Dev` values. See
[Issuers](CONFIGURATION.md#issuers) for the services of each variant and for adding your own.

### Running with local services

The first step is to run the backend services locally — the issuer and the web verifier (its UI and endpoint). Follow these repositories for instructions:
* [Issuer](https://github.com/eu-digital-identity-wallet/eudi-srv-web-issuing-eudiw-py)
* [Web Verifier UI](https://github.com/eu-digital-identity-wallet/eudi-web-verifier)
* [Web Verifier Endpoint](https://github.com/eu-digital-identity-wallet/eudi-srv-web-verifier-endpoint-23220-4-kt)

To use them, add the local issuer to `issuersConfig` in `WalletKitConfigImpl`: an offer or scoped
issuance from an issuer not listed there is refused. Sign the issuer's metadata with a certificate that
chains to the access-certificate (WRPAC) trusted list (`wrpacProviders`; the static fallback roots do not
count), since `requireSignedMetadata` is `true`, and give the verifier an access certificate that chains to
the same list, since `readerTrustPolicy` is `.enforce`. See [Issuers](CONFIGURATION.md#issuers) and
[Trust](CONFIGURATION.md#trust).

### How to work with self-signed certificates on iOS

To enable the app to interact with a locally running service, a minor code change is required.

> Warning: this change turns off server certificate validation for the host it names. It applies to
> the session that carries the app's own requests, WalletKit's OpenID4VCI and OpenID4VP traffic, and
> its fetch of SD-JWT issuer keys when the credential carries no `x5c` chain. The issuer's system
> sign-in sheet (`ASWebAuthenticationSession`) and the RQES library's requests (`URLSession.shared`)
> require a local certificate trusted by the simulator or device. Use this change only for local
> development and never let it reach a release build. See
> [Network Security](GO_LIVE.md#network-security) in the go-live guide.

Before running the app in the simulator, add the following lines of code to the top of the `NetworkSessionProvider.swift` file inside the `logic-api` module (the type you edit is `NetworkSessionProviderImpl`), directly below the import statements. Set `developmentHost` to the host name or IP address of your local services.

```swift
/// Accepts the self-signed certificate of one local development host. Never ship it.
final class SelfSignedDelegate: NSObject, URLSessionDelegate {

  /// The only host whose server certificate is accepted without validation.
  private let developmentHost = "localhost"

  func urlSession(
    _ session: URLSession,
    didReceive challenge: URLAuthenticationChallenge,
    completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
  ) {
    let space = challenge.protectionSpace
    guard space.authenticationMethod == NSURLAuthenticationMethodServerTrust,
          space.host == developmentHost,
          let trust = space.serverTrust else {
      completionHandler(.performDefaultHandling, nil)
      return
    }
    completionHandler(.useCredential, URLCredential(trust: trust))
  }
}

let walletSession: URLSession = {
  let delegate = SelfSignedDelegate()
  let configuration = NetworkSessionProviderImpl.makeConfiguration(networkConfig: NetworkConfigImpl())
  return URLSession(
    configuration: configuration,
    delegate: delegate,
    delegateQueue: nil
  )
}()
```

Once the above is in place, adjust the initializer:

```swift
init(networkConfig: NetworkConfig) {
  self.urlSession = walletSession
}
```

The app then accepts the self-signed certificate of `developmentHost`, and every other host and
challenge keeps the system's default handling. Revert both changes before you build anything you
distribute.

## Document Provider extension configuration

The identifiers, groups and entitlements of the `EudiReferenceWalletIDProvider` extension are described in
[Digital Credentials API](CONFIGURATION.md#digital-credentials-api).

## Production note

Before you create a production build, follow the [go-live guide](GO_LIVE.md).
