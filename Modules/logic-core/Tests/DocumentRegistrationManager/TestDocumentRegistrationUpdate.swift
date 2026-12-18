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
@testable import logic_core
@testable import logic_test

final class TestDocumentRegistrationUpdate: EudiTest {

  func testReconcile_WhenTheSharedStoreCannotBeRead_ThenSkipsTheUpdate() async {
    // Given
    let updates = RecordingDocumentRegistrationUpdate(current: nil)

    // When
    await reconcile(updates)

    // Then
    let applied = await updates.applied
    XCTAssertEqual(applied, [])
  }

  func testReconcile_WhenTheSharedStoreIsEmpty_ThenWithdrawsRegistrations() async {
    // Given
    let updates = RecordingDocumentRegistrationUpdate(current: [])

    // When
    await reconcile(updates)

    // Then
    let applied = await updates.applied
    XCTAssertEqual(applied, [[]])
  }

  func testReconcile_WhenADocumentIsAddedDuringTheUpdate_ThenAppliesTheNewSnapshot() async {
    // Given
    let first = descriptor("first")
    let second = descriptor("second")
    let updates = RecordingDocumentRegistrationUpdate(current: [first], next: [first, second])

    // When
    await reconcile(updates)

    // Then
    let applied = await updates.applied
    XCTAssertEqual(applied, [[first], [first, second]])
  }

  func testReconcile_WhenTheLastDocumentIsDeletedDuringTheUpdate_ThenWithdrawsIt() async {
    // Given
    let first = descriptor("first")
    let updates = RecordingDocumentRegistrationUpdate(current: [first], next: [])

    // When
    await reconcile(updates)

    // Then
    let applied = await updates.applied
    XCTAssertEqual(applied, [[first], []])
  }

  func testSnapshot_WhenOffering_ThenIncludesOnlyUnblockedDocuments() async {
    // Given
    let mdl = descriptor("mdl")
    let pid = descriptor("pid")

    // When
    let descriptors = await DocumentRegistrationUpdate.snapshot(
      isOffering: true,
      blockedDocumentIds: { ["pid"] },
      candidates: { [mdl, pid] }
    )

    // Then
    XCTAssertEqual(descriptors, [mdl])
  }

  func testSnapshot_WhenTheOfferingIsOff_ThenReturnsEmptyEvenIfDocumentsCannotBeRead() async {
    // When
    let descriptors = await DocumentRegistrationUpdate.snapshot(
      isOffering: false,
      blockedDocumentIds: { [] },
      candidates: { throw WalletCoreError.unableFetchDocuments }
    )

    // Then
    XCTAssertEqual(descriptors, [])
  }

  func testSnapshot_WhenRevocationRecordsCannotBeRead_ThenReturnsAnEmptyDesiredSet() async {
    // When
    let descriptors = await DocumentRegistrationUpdate.snapshot(
      isOffering: true,
      blockedDocumentIds: { throw WalletCoreError.unableFetchDocuments },
      candidates: { throw WalletCoreError.unableFetchDocuments }
    )

    // Then
    XCTAssertEqual(descriptors, [])
  }

  func testSnapshot_WhenDocumentsCannotBeRead_ThenReturnsNoSnapshot() async {
    // When
    let descriptors = await DocumentRegistrationUpdate.snapshot(
      isOffering: true,
      blockedDocumentIds: { [] },
      candidates: { throw WalletCoreError.unableFetchDocuments }
    )

    // Then
    XCTAssertNil(descriptors)
  }

  func testSnapshot_WhenDocumentsCannotBeReadAndThereAreKnownRevocations_ThenReturnsEmpty() async {
    // When
    let snapshot = await DocumentRegistrationUpdate.snapshot(
      isOffering: true,
      blockedDocumentIds: { ["blocked"] },
      candidates: { throw WalletCoreError.unableFetchDocuments }
    )

    // Then
    XCTAssertEqual(snapshot, [])
  }

}

private extension TestDocumentRegistrationUpdate {

  func reconcile(_ updates: RecordingDocumentRegistrationUpdate) async {
    await DocumentRegistrationUpdate.reconcile(
      snapshot: { await updates.snapshot() },
      apply: { await updates.record($0) }
    )
  }

  func descriptor(_ id: String) -> RegistrationDescriptor {
    RegistrationDescriptor(
      documentIdentifier: id,
      documentType: "eu.europa.ec.eudi.pid.1",
      isSDJWT: false,
      invalidationDate: nil
    )
  }
}

private actor RecordingDocumentRegistrationUpdate {

  private var current: [RegistrationDescriptor]?
  private var next: [RegistrationDescriptor]?
  private(set) var applied: [[RegistrationDescriptor]] = []

  init(current: [RegistrationDescriptor]?, next: [RegistrationDescriptor]? = nil) {
    self.current = current
    self.next = next
  }

  func snapshot() -> [RegistrationDescriptor]? {
    current
  }

  func record(_ descriptors: [RegistrationDescriptor]) {
    applied.append(descriptors)
    if let next {
      current = next
      self.next = nil
    }
  }
}
