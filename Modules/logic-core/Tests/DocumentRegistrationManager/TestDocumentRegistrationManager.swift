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
import IdentityDocumentServices
@testable import logic_core
@testable import logic_test

final class TestDocumentRegistrationManager: EudiTest {

  func testMayRegister_WhenIosHasNotDeterminedTheAuthorisation_ThenRegistersSoThatItIsAuthorised() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("IdentityDocumentServices needs iOS 26") }

    // When
    let notDetermined = DocumentRegistrationManagerImpl.mayRegister(with: .notDetermined)
    let authorized = DocumentRegistrationManagerImpl.mayRegister(with: .authorized)

    // Then
    XCTAssertTrue(notDetermined)
    XCTAssertTrue(authorized)
  }

  func testMayRegister_WhenTheUserTurnedTheProviderOffOrTheDeviceCannotProvide_ThenDoesNotRegister() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("IdentityDocumentServices needs iOS 26") }

    // When
    let notAuthorized = DocumentRegistrationManagerImpl.mayRegister(with: .notAuthorized)
    let notSupported = DocumentRegistrationManagerImpl.mayRegister(with: .notSupported)

    // Then
    XCTAssertFalse(notAuthorized)
    XCTAssertFalse(notSupported)
  }

  func testRegistration_WhenTheDocumentIsAnMdoc_ThenItIsRegisteredWhateverItsType() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("IdentityDocumentServices needs iOS 26") }

    // When
    let pid = descriptor(type: "eu.europa.ec.eudi.pid.1", isSDJWT: false).registration
    let ehic = descriptor(type: "eu.europa.ec.eudi.ehic.1", isSDJWT: false).registration

    // Then
    XCTAssertTrue(pid is MobileDocumentRegistration)
    XCTAssertTrue(ehic is MobileDocumentRegistration)
  }

  func testRegistration_WhenTheMdocTypeIsOutsideTheProviderEntitlement_ThenItIsStillRegistered() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("IdentityDocumentServices needs iOS 26") }

    // When
    let tax = descriptor(type: "eu.europa.ec.eudi.tax.1", isSDJWT: false).registration as? MobileDocumentRegistration

    // Then
    XCTAssertEqual(tax?.mobileDocumentType, "eu.europa.ec.eudi.tax.1")
    XCTAssertEqual(tax?.documentIdentifier, "id")
  }

  func testRegistration_WhenTheDocumentIsAnSdJwtPidAndTheSystemCanRegisterOne_ThenItIsRegistered() throws {
    guard #available(iOS 27.3, *) else { throw XCTSkip("Verifiable credential registration needs iOS 27.3") }

    // When
    let pid = descriptor(type: "urn:eudi:pid:1", isSDJWT: true).registration as? VerifiableCredentialRegistration

    // Then
    XCTAssertEqual(pid?.verifiableCredentialTypes, ["urn:eudi:pid:1"])
    XCTAssertEqual(pid?.documentIdentifier, "id")
  }

  func testRegistration_WhenTheSdJwtVctIsOneWalletKitCannotDescribe_ThenNothingIsRegistered() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("IdentityDocumentServices needs iOS 26") }

    // When
    let ehic = descriptor(type: "urn:eudi:ehic:1", isSDJWT: true).registration

    // Then
    XCTAssertNil(ehic)
  }

  func testRegistration_WhenAnMdocTypeIsCarriedByAnSdJwt_ThenNothingIsRegistered() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("IdentityDocumentServices needs iOS 26") }

    // When
    let mismatched = descriptor(type: "eu.europa.ec.eudi.pid.1", isSDJWT: true).registration

    // Then
    XCTAssertNil(mismatched)
  }

  func testNeedsWrite_WhenTheStoreHoldsTheSameMdocRegistration_ThenItIsNotWrittenAgain() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("IdentityDocumentServices needs iOS 26") }

    // Given
    let registration = try XCTUnwrap(descriptor(type: "eu.europa.ec.eudi.pid.1", isSDJWT: false).registration)
    let registered = descriptor(type: "eu.europa.ec.eudi.pid.1", isSDJWT: false).registration

    // When
    let isWriteNeeded = DocumentRegistrationManagerImpl.needsWrite(registration, registered: registered)

    // Then
    XCTAssertFalse(isWriteNeeded)
  }

  func testNeedsWrite_WhenTheMdocIsNewOrItsTypeOrExpiryChanged_ThenItIsWritten() throws {
    guard #available(iOS 26.0, *) else { throw XCTSkip("IdentityDocumentServices needs iOS 26") }

    // Given
    let registration = try XCTUnwrap(descriptor(type: "eu.europa.ec.eudi.pid.1", isSDJWT: false).registration)
    let otherType = try XCTUnwrap(descriptor(type: "eu.europa.ec.eudi.ehic.1", isSDJWT: false).registration)
    let otherExpiry = try XCTUnwrap(
      descriptor(
        type: "eu.europa.ec.eudi.pid.1",
        isSDJWT: false,
        invalidationDate: Date(timeIntervalSince1970: 0)
      ).registration
    )

    // When
    let isWriteNeeded = [nil, otherType, otherExpiry].map { registered in
      DocumentRegistrationManagerImpl.needsWrite(registration, registered: registered)
    }

    // Then
    XCTAssertEqual(isWriteNeeded, [true, true, true])
  }

  func testNeedsWrite_WhenTheDocumentIsAnSdJwt_ThenOnlyAChangeOfFormatTypeOrExpiryIsWritten() throws {
    guard #available(iOS 27.3, *) else { throw XCTSkip("Verifiable credential registration needs iOS 27.3") }

    // Given
    let registration = try XCTUnwrap(descriptor(type: "urn:eudi:pid:1", isSDJWT: true).registration)
    let same = try XCTUnwrap(descriptor(type: "urn:eudi:pid:1", isSDJWT: true).registration)
    let mdoc = try XCTUnwrap(descriptor(type: "eu.europa.ec.eudi.pid.1", isSDJWT: false).registration)
    let otherType = try XCTUnwrap(descriptor(type: "urn:eudi:pid:de:1", isSDJWT: true).registration)
    let otherExpiry = try XCTUnwrap(
      descriptor(
        type: "urn:eudi:pid:1",
        isSDJWT: true,
        invalidationDate: Date(timeIntervalSince1970: 0)
      ).registration
    )

    // When
    let isWriteNeeded = [same, mdoc, otherType, otherExpiry].map { registered in
      DocumentRegistrationManagerImpl.needsWrite(registration, registered: registered)
    }
    let isMdocWriteNeeded = DocumentRegistrationManagerImpl.needsWrite(mdoc, registered: registration)

    // Then
    XCTAssertEqual(isWriteNeeded, [false, true, true, true])
    XCTAssertTrue(isMdocWriteNeeded)
  }
}

@available(iOS 26.0, *)
private extension TestDocumentRegistrationManager {

  func descriptor(
    type: String,
    isSDJWT: Bool,
    invalidationDate: Date? = nil
  ) -> RegistrationDescriptor {
    RegistrationDescriptor(
      documentIdentifier: "id",
      documentType: type,
      isSDJWT: isSDJWT,
      invalidationDate: invalidationDate
    )
  }
}
