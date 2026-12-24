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
import EudiWalletKit
@testable import logic_core
@testable import logic_test

/// What the wallet tells the user about a verifier's registration, and what it keeps for the history.
final class TestWalletKitControllerVerifierRegistration: EudiTest {

  private let checks = RegistrationCheckProviderImpl()

  func testGetVerifierRegistration_WhenTheCheckIsOff_ThenSaysNothingAboutTheRegistration() async throws {
    // Given
    let controller = makeController(isRegistrationChecked: false)

    // When
    let registration = await registration(from: controller, policy: try policy(), trustViolations: ["expired"])

    // Then
    XCTAssertEqual(registration, expected(name: "Access certificate", uniqueId: nil, status: .notSupported))
    let check = await checks.removeCheck(for: "transaction")
    XCTAssertEqual(check, .notEvaluated)
  }

  func testGetVerifierRegistration_WhenTheRequestHasNoRegistration_ThenIsNotSupported() async {
    // Given
    let controller = makeController(isRegistrationChecked: true)

    // When
    let registration = await registration(from: controller, policy: nil, trustViolations: [])

    // Then
    XCTAssertEqual(registration, expected(name: "Access certificate", uniqueId: nil, status: .notSupported))
    let check = await checks.removeCheck(for: "transaction")
    XCTAssertEqual(check, .notEvaluated)
  }

  func testGetVerifierRegistration_WhenTheRegistrationCannotBeRead_ThenIsNotVerified() async {
    // Given
    let controller = makeController(isRegistrationChecked: true)

    // When
    let registration = await registration(from: controller, policy: nil, trustViolations: ["not decoded"])

    // Then
    XCTAssertEqual(registration, expected(name: "Access certificate", uniqueId: nil, status: .notVerified(details: nil)))
    let check = await checks.removeCheck(for: "transaction")
    XCTAssertEqual(check, .notVerified)
  }

  func testGetVerifierRegistration_WhenTheRegistrationIsTrusted_ThenIsVerifiedUnderItsRegisteredName() async throws {
    // Given
    let controller = makeController(isRegistrationChecked: true)
    let overasked = OveraskedClaim(attestationType: "eu.europa.ec.eudi.pid.1", path: nil)

    // When
    let registration = await registration(
      from: controller,
      policy: try policy(),
      trustViolations: [],
      overaskedClaims: [overasked]
    )

    // Then
    XCTAssertEqual(
      registration,
      expected(name: "Registered name", uniqueId: "verifier-1", status: .verified(details: details, overaskedClaims: [overasked]))
    )
    let check = await checks.removeCheck(for: "transaction")
    XCTAssertEqual(check, .verified)
  }

  func testGetVerifierRegistration_WhenTheRegistrationIsNotTrusted_ThenShowsTheAccessCertificatesName() async throws {
    // Given
    let controller = makeController(isRegistrationChecked: true)

    // When
    let registration = await registration(from: controller, policy: try policy(), trustViolations: ["expired"])

    // Then
    XCTAssertEqual(
      registration,
      expected(name: "Access certificate", uniqueId: "verifier-1", status: .notVerified(details: details))
    )
    let check = await checks.removeCheck(for: "transaction")
    XCTAssertEqual(check, .notVerified)
  }

  func testGetVerifierRegistration_WhenItBelongsToAnotherParty_ThenTheHistoryKeepsThat() async throws {
    // Given
    let controller = makeController(isRegistrationChecked: true)

    // When
    _ = await registration(
      from: controller,
      policy: try policy(),
      trustViolations: ["other party"],
      isNotBoundToRequester: true
    )

    // Then
    let check = await checks.removeCheck(for: "transaction")
    XCTAssertEqual(check, .notBoundToRequester)
  }

  func testGetVerifierRegistration_WhenTheRequesterDidNotAuthenticate_ThenTheHistoryDoesNotCallItVerified() async throws {
    // Given
    let controller = makeController(isRegistrationChecked: true)

    // When
    let registration = await registration(
      from: controller,
      policy: try policy(),
      trustViolations: [],
      verifierIsTrusted: false
    )

    // Then
    XCTAssertFalse(registration.isVerified)
    let check = await checks.removeCheck(for: "transaction")
    XCTAssertEqual(check, .notVerified)
  }

  func testGetVerifierRegistration_WhenTwoRequestsAreShown_ThenEachKeepsItsOwnOutcome() async throws {
    // Given
    let controller = makeController(isRegistrationChecked: true)

    // When
    _ = await registration(from: controller, policy: try policy(), trustViolations: [], transactionIdentifier: "first")
    _ = await registration(from: controller, policy: nil, trustViolations: [], transactionIdentifier: "second")

    // Then
    let first = await checks.removeCheck(for: "first")
    let second = await checks.removeCheck(for: "second")
    XCTAssertEqual(first, .verified)
    XCTAssertEqual(second, .notEvaluated)
  }

  func testGetVerifierRegistrationForFailedRequest_WhenNoRegistrationWasRead_ThenReturnsNone() async {
    // Given
    let controller = makeController(isRegistrationChecked: true)

    // When
    let registration = await controller.getVerifierRegistrationForFailedRequest()

    // Then
    XCTAssertNil(registration)
  }

  func testGetVerifierRegistrationForFailedRequest_WhenARegistrationWasRead_ThenItsVerifierIsNotVerified() async throws {
    // Given
    let controller = makeController(isRegistrationChecked: true)
    await controller.wallet.wrpRegistrationValidator.keep(try policy())

    // When
    let registration = await controller.getVerifierRegistrationForFailedRequest()

    // Then
    XCTAssertEqual(registration?.name, "Registered name")
    XCTAssertEqual(registration?.isVerified, false)
  }
}

private extension WrpVpRegistrationValidator {

  /// Stands in for a request whose registration certificate was read.
  func keep(_ policy: WrpRegistrationPolicy) {
    wrpVpRegistrationPolicy = policy
  }
}

private extension TestWalletKitControllerVerifierRegistration {

  /// The details `policy()` holds.
  var details: RegistrationDetails {
    RegistrationDetails(
      tradeName: "Registered name",
      uniqueId: "verifier-1",
      logoUrl: nil,
      intendedUse: "Age check",
      privacyPolicyUrl: URL(string: "https://verifier.example/privacy"),
      serviceDescription: "Shop"
    )
  }

  func makeController(isRegistrationChecked: Bool) -> WalletKitControllerImpl {
    TestWalletKitControllerOffer.makeController(
      issuer: "https://issuer.example",
      deferredIssuanceStorageController: StubDeferredIssuanceStorageController(),
      registrationCheckProvider: checks,
      isRegistrationChecked: isRegistrationChecked
    )
  }

  /// The registration shown for a request whose access certificate names "Access certificate".
  func registration(
    from controller: WalletKitControllerImpl,
    policy: WrpRegistrationPolicy?,
    trustViolations: [String],
    overaskedClaims: [OveraskedClaim] = [],
    verifierIsTrusted: Bool = true,
    isNotBoundToRequester: Bool = false,
    transactionIdentifier: String = "transaction"
  ) async -> RelyingPartyRegistration {
    await controller.getVerifierRegistration(
      policy: policy,
      trustViolations: trustViolations,
      overaskedClaims: overaskedClaims,
      verifierName: "Access certificate",
      verifierIsTrusted: verifierIsTrusted,
      isNotBoundToRequester: isNotBoundToRequester,
      transactionIdentifier: transactionIdentifier
    )
  }

  func expected(name: String, uniqueId: String?, status: RegistrationStatus) -> RelyingPartyRegistration {
    RelyingPartyRegistration(name: name, uniqueId: uniqueId, isVerified: true, logoUrl: nil, registration: status)
  }

  func policy() throws -> WrpRegistrationPolicy {
    try JSONDecoder().decode(
      WrpRegistrationPolicy.self,
      from: Data(
        """
        {
          "sub": "verifier-1",
          "name": "Registered name",
          "purpose": [{ "lang": "en", "value": "Age check" }],
          "privacy_policy": "https://verifier.example/privacy",
          "srv_description": [{ "lang": "en", "value": "Shop" }]
        }
        """.utf8
      )
    )
  }
}
