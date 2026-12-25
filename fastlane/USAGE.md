# Fastlane Usage

This file documents how to use the Fastlane lanes in this project. The generated lane list remains
in `fastlane/README.md` and may be overwritten by Fastlane.

## Prerequisites

Install Ruby dependencies from the repository root:

```bash
bundle install
```

Run lanes through Bundler, in a UTF-8 locale as fastlane requires. Without one, `xcpretty` can stop
at the first non-ASCII character of the test output:

```bash
export LC_ALL=en_US.UTF-8
export LANG=en_US.UTF-8
APP_SCHEME="EUDI Wallet Dev" bundle exec fastlane ios tests
```

The `tests` lane stops unless a scheme is given, through `APP_SCHEME` or as a lane parameter
(`bundle exec fastlane ios tests scheme:"EUDI Wallet Dev"`). Neither test lane names a simulator, so
`scan` picks one unless `SCAN_DEVICE` is set.

The lanes build the Xcode project, schemes and configurations described in
[../wiki/HOW_TO_BUILD.md](../wiki/HOW_TO_BUILD.md).

## Common Lanes

| Lane | Purpose |
| --- | --- |
| `ios tests` | Runs the selected scheme's test plan with `scan`. |
| `ios code_coverage` | Runs tests with coverage enabled and generates `xcov` output in `xcov_output/`. Failing tests do not fail the lane (`fail_build: false`); read the test results there. `fastlane/.xcovignore` leaves out test code, the app shell, configuration, errors, views and other UI components, UI models, accessibility identifiers, data models and attributes, routes, dependency injection, two named controllers, one interactor and the `logic-business` support folders; view models, extensions, the navigation host and the storage controllers are counted. xcov matches each entry, lowercased, against file names as a regular expression anchored at the end, or as a path prefix. |
| `ios deploy` | Stops unless every tracked file is committed and unless the BrowserStack settings are complete or absent (`check_browserstack`), then pulls the latest Git state, creates an App Store Connect API key, calculates a build number from TestFlight, sets version and build number values, archives the app, uploads it to App Store Connect/TestFlight, restores the project version values with `reset_project`, uploads the IPA to BrowserStack App Automate under the full version name (for example `2026.11.211-Dev.ipa`) when BrowserStack credentials are set, deletes the IPA and dSYM files, tags the release, pushes the tag to any configured remote, and optionally creates a GitHub release. |
| `ios upload_appstore` | Uploads the generated IPA to App Store Connect/TestFlight with `pilot`, without waiting for processing or distributing the build to testers. |
| `ios prepare_binary` | Renames the IPA at `APP_IPA_PATH` (or `ipaPath:`) to the full version name given as `appVersion:` and records the new path, so `clean_build_artifacts` deletes it. `deploy` runs it before the BrowserStack upload. |
| `ios check_browserstack` | Returns `false` when `BROWSERSTACK_USERNAME` and `BROWSERSTACK_ACCESS_KEY` are both empty. Otherwise it stops unless both are set together with `BROWSERSTACK_CUSTOM_ID` and `BROWSERSTACK_IOS_KEYCHAIN_SUPPORT` (`true` or `false`), and returns `true`. |
| `ios upload_browserstack` | Runs `check_browserstack` and stops when the upload is not configured, then uploads an IPA to BrowserStack App Automate with the BrowserStack plugin and the `BROWSERSTACK_` variables: the IPA given as `filePath:`, otherwise `APP_IPA_PATH`. Run it on its own to retry an upload that failed in `deploy`, passing the renamed IPA as `filePath:`. |
| `ios github_release` | Creates a GitHub release from the repository, token, tag and version that `deploy` passes in. |
| `ios upload_tag` | Sets the URL of the `origin` remote to the given remote and pushes a Git tag to it. The previous URL is not restored. |
| `ios update_build_number` | Updates build numbers in plist and Xcode project values for configured targets. |
| `ios update_version` | Updates marketing version in the Xcode project for configured targets and configuration. |
| `ios reset_project` | Restores every tracked `.pbxproj` and `.plist` file from Git (`git checkout`), which puts the build number and version values back to the repository defaults and keeps the project file in the layout it was committed in. Uncommitted edits to those files are discarded; other files are left alone. |
| `ios build_number` | Adds one to the build number passed in; `deploy` passes the latest TestFlight build number. |
| `ios tag_name` | Builds the release tag name. |
| `ios full_version` | Builds the CalVer-style full version string. |
| `ios minified_version` | Computes and writes the App Store-compatible version without the build-type suffix. |

The lanes after `deploy` are helpers that `deploy` calls, directly or through another helper. Apart from
`reset_project`, which takes no parameters (see its row above for what it discards), and `check_browserstack` and
`upload_browserstack`, which read the `BROWSERSTACK_` variables (and `APP_IPA_PATH`) and can run on their own, they take lane parameters rather than
environment variables, and most of them fail when run on their own without those parameters.

## Required Environment Variables

Set the variables in the environment or in an env file: `--env <name>` loads `fastlane/.env.<name>` (for example
`bundle exec fastlane ios deploy --env demo`). `.gitignore` covers `.env.dev`, `.env.demo` and `*.p8` only; keep any
other env file and every key out of Git.

The `tests` and `code_coverage` lanes expect:

| Variable | Required for | Meaning |
| --- | --- | --- |
| `APP_PROJECT` | Coverage | Xcode project path, for example `EudiReferenceWallet.xcodeproj`. |
| `APP_SCHEME` | Tests and coverage | Scheme to test, for example `EUDI Wallet Dev`, `EUDI Wallet Demo`, or a production scheme. |
| `XCOV_EXCLUDE_TARGETS` | Coverage | Optional comma-separated targets to exclude from coverage, named as in the coverage report, for example `EudiReferenceWalletIDProvider.appex`. |
| `SCAN_DEVICE` | Tests and coverage | Optional simulator to test on, with its runtime, for example `iPhone 17 Pro (26.5)`; use one that `xcrun simctl list devices available` lists. Without it, `scan` picks a simulator. |

The `deploy` lane expects:

| Variable | Required for | Meaning |
| --- | --- | --- |
| `APP_SCHEME` | Archive | Scheme to archive. Production should use a dedicated production scheme. |
| `APP_BUILD_TYPE` | Versioning and tags | Release label used in generated version and tag values, for example `Demo` or `Prod`. |
| `APP_TARGETS` | Versioning | Comma-separated targets whose build number/version should be updated. Include the extension target where needed. |
| `APP_VERSION_CONFIG` | Versioning | Build configuration to update, for example `Release Demo` or `Release Prod`. |
| `APP_TAG` | Tags | Tag namespace or brand segment used in the generated Git tag. |
| `APP_BUNDLE_ID` | Upload and export options | Main app bundle identifier. |
| `APP_PROVISION_PROFILE` | Export options | Main app provisioning profile name. |
| `APP_IPA_PATH` | Upload | Path to the generated IPA. |
| `TESTFLIGHT_GROUPS` | Upload | Optional comma-separated TestFlight groups, passed to `pilot`. They have no effect at present: the lane sets `skip_waiting_for_build_processing`, so `pilot` returns before it distributes the build. Assign testers in App Store Connect. |
| `CONNECT_KEY_ID` | App Store Connect | App Store Connect API key ID. |
| `CONNECT_ISSUER_ID` | App Store Connect | App Store Connect API issuer ID. |
| `CONNECT_KEY_PATH` | App Store Connect | Path to the private key file injected by CI secret storage. |
| `CONNECT_APPLE_ID` | App Store Connect | Apple account used by Fastlane metadata (read by `fastlane/Appfile`, as are the next three). |
| `CONNECT_ITC_TEAM_ID` | App Store Connect | App Store Connect team ID. |
| `CONNECT_TEAM_NAME` | App Store Connect | Apple Developer team name. |
| `CONNECT_TEAM_ID` | App Store Connect | Apple Developer team ID. |
| `PROD_REMOTE_REPO` | Optional tag upload | Remote URL to push tags to a production mirror. `upload_tag` sets `origin` to this URL. |
| `DEV_REMOTE_REPO` | Optional tag upload | Remote URL to push tags to a development mirror, after the production one. `upload_tag` sets `origin` to this URL. |
| `GITHUB_RELEASE_REPO` | Optional GitHub release | Repository name for GitHub releases, for example `owner/repo`. |
| `GITHUB_RELEASE_TOKEN` | Optional GitHub release | Token used by Fastlane to create the release. |
| `BROWSERSTACK_USERNAME` | Optional BrowserStack upload | BrowserStack user name. `deploy` skips the BrowserStack upload when this and `BROWSERSTACK_ACCESS_KEY` are both empty. When either is set, `deploy` checks before it builds anything that both are set, with `BROWSERSTACK_CUSTOM_ID` and `BROWSERSTACK_IOS_KEYCHAIN_SUPPORT`, and stops if one is missing. |
| `BROWSERSTACK_ACCESS_KEY` | Optional BrowserStack upload | BrowserStack access key. Keep it in an env file or CI secret storage, never in Git. With `--env`, an empty line for a key in the env file overrides the value set in the environment; leave the key out of the file when CI provides it. |
| `BROWSERSTACK_CUSTOM_ID` | BrowserStack upload | Required with the credentials. Custom ID given to the upload, for example `eudi-wallet-ios`. Tests can name the app by it; it refers to the latest upload with that ID. |
| `BROWSERSTACK_IOS_KEYCHAIN_SUPPORT` | BrowserStack upload | Required with the credentials: `true` or `false`, in any case. `true` has BrowserStack adjust the keychain access group that re-signing changes and clear the keychain after every test session, so each session starts with an empty wallet. The wallet keeps its keys and documents in the keychain and reads its access group at runtime; set it to `true`. |

Extension provisioning profile:

The lane passes only the main app's profile to `build_app` explicitly. The app embeds
`EudiReferenceWalletIDProvider`; both targets sign manually with the profile their `PROVISIONING_PROFILE_SPECIFIER`
names, so set both in the production configuration: the archive is signed with them, and gym adds the extension's
profile to the export mapping. An explicit entry, as in the mapping below (which reads two more variables,
`APP_EXTENSION_BUNDLE_ID` and `APP_EXTENSION_PROVISION_PROFILE`), replaces the project's profile only when its name
contains the export method. gym compares with the older name `app-store`, so a name such as "Wallet App Store"
matches.
The selected extension profile must grant the Mobile Document Provider document types specified in the extension's
entitlements. See [the extension setup](../wiki/CONFIGURATION.md#step-by-step-setup).

## Example Commands

Run tests for the Dev scheme:

```bash
APP_SCHEME="EUDI Wallet Dev" \
SCAN_DEVICE="iPhone 17 Pro (26.5)" \
bundle exec fastlane ios tests
```

Run coverage for the Dev scheme:

```bash
APP_PROJECT="EudiReferenceWallet.xcodeproj" \
APP_SCHEME="EUDI Wallet Dev" \
SCAN_DEVICE="iPhone 17 Pro (26.5)" \
XCOV_EXCLUDE_TARGETS="EudiReferenceWalletIDProvider.appex" \
bundle exec fastlane ios code_coverage
```

Deploy a controlled Demo build to TestFlight:

```bash
APP_SCHEME="EUDI Wallet Demo" \
APP_BUILD_TYPE="Demo" \
APP_TARGETS="EudiWallet,EudiReferenceWalletIDProvider" \
APP_VERSION_CONFIG="Release Demo" \
APP_TAG="Wallet" \
APP_BUNDLE_ID="eu.europa.ec.euidi" \
APP_PROVISION_PROFILE="EUDI Demo Release" \
APP_IPA_PATH="./EudiWallet.ipa" \
CONNECT_KEY_ID="<key-id>" \
CONNECT_ISSUER_ID="<issuer-id>" \
CONNECT_KEY_PATH="<path-to-private-key>" \
CONNECT_APPLE_ID="<apple-id>" \
CONNECT_ITC_TEAM_ID="<itc-team-id>" \
CONNECT_TEAM_NAME="<team-name>" \
CONNECT_TEAM_ID="<team-id>" \
bundle exec fastlane ios deploy
```

Retry a BrowserStack upload that failed in `deploy`, while the renamed IPA is still in place:

```bash
bundle exec fastlane ios upload_browserstack filePath:2026.11.211-Dev.ipa --env dev
```

Optional explicit export mapping for the embedded extension:

```ruby
provisioningProfiles = {
  ENV["APP_BUNDLE_ID"] => ENV["APP_PROVISION_PROFILE"],
  ENV["APP_EXTENSION_BUNDLE_ID"] => ENV["APP_EXTENSION_PROVISION_PROFILE"]
}
```

## Production Notes

Before using Fastlane for production:

* Create the production variant, configurations and scheme as in
  [Step 1](../wiki/GO_LIVE.md#step-1-create-the-production-build) of the go-live guide, for the app and the
  extension. Set `APP_SCHEME` and `APP_VERSION_CONFIG` to them.
* Give the Identity Document Provider extension its production profile through its
  `PROVISIONING_PROFILE_SPECIFIER` in the production configuration.
* Add secret scanning and demo-endpoint checks before upload.
* Archive the IPA, dSYM files, entitlements, provisioning profile metadata, dependency report, SBOM,
  signing certificate fingerprint, Git commit, and test reports. The current `deploy` lane deletes the
  IPA and dSYM files after the upload, so add a step that copies them before `clean_build_artifacts`.
* Store App Store Connect API keys, certificates, profiles, and passwords only in approved CI secret
  storage.
* Do not rely on TestFlight build numbers as the only source of production release numbering unless
  the release process explicitly approves it.

## Release Cautions

The current `deploy` lane stops when a tracked file has uncommitted changes, so the build and its
tag match `HEAD`, and when the BrowserStack settings are only partly set (`check_browserstack`), before
it pulls or builds anything. It then mutates version and build number values, archives the app, uploads it to
App Store Connect/TestFlight and restores the project version values from Git. When BrowserStack
credentials are set, it then renames the IPA to the full version name (`prepare_binary`) and uploads
it to BrowserStack App Automate; if that upload fails, the lane stops there: the TestFlight build
stays without a tag (the next run takes the next build number), and the renamed IPA is kept, so
`upload_browserstack` can retry it. Then it deletes the IPA and
dSYM files. Only then does it create a Git tag, push it to the configured remotes and, if
configured, create a GitHub release. To push the tag, `upload_tag` sets the URL of the `origin`
remote to `PROD_REMOTE_REPO` or `DEV_REMOTE_REPO` and does not restore it, so after a run `origin`
points at the last of them. Run the lane from a controlled CI environment.

BrowserStack re-signs the IPA with its own profile and keeps only the entitlements it lists: keychain
access groups, and app groups only when the upload asks for them, which this lane does not. The
Identity Document Provider entitlement is not among them. Without the app group the app keeps its data
and preferences in its own container, and the Digital Credentials API extension cannot be tested on
BrowserStack.

If the lane fails before `reset_project`, the version and build-number changes stay in the working tree and the next
`deploy` stops on them; restore them with `bundle exec fastlane ios reset_project`.

For production, ensure the pipeline fails if the archive contains any of the demo values listed in
[Automated Checks](../wiki/GO_LIVE.md#automated-checks).

For the complete production release process, see [../wiki/GO_LIVE.md](../wiki/GO_LIVE.md).
