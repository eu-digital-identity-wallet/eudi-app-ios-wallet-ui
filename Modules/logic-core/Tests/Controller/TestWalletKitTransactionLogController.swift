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
import logic_storage
@testable import logic_core
@testable import logic_test

/// What WalletKit's history entries keep of the wallet's own records when they are written.
final class TestWalletKitTransactionLogController: EudiTest {

  private let checks = RegistrationCheckProviderImpl()
  private let history = StubTransactionLogStorageController()

  func testLog_WhenAPresentationWasChecked_ThenItsOutcomeIsStoredOnce() async throws {
    // Given
    let controller = makeController()
    await checks.record(.verified, for: "presentation")

    // When
    try await controller.log(transaction: presentation(id: "presentation"))

    // Then
    let stored = try await history.retrieve("presentation")
    let kept = await checks.removeCheck(for: "presentation")
    XCTAssertEqual(stored.registrationCheck, RecordedRegistrationCheck.verified.rawValue)
    XCTAssertNil(kept)
  }

  func testLog_WhenAnotherPresentationWasChecked_ThenItsOutcomeIsNotUsed() async throws {
    // Given
    let controller = makeController()
    await checks.record(.verified, for: "other-presentation")

    // When
    try await controller.log(transaction: presentation(id: "presentation"))

    // Then
    let stored = try await history.retrieve("presentation")
    XCTAssertNil(stored.registrationCheck)
  }

  func testLog_WhenAnEntryIsWrittenAgain_ThenKeepsWhatTheAppStoredWithIt() async throws {
    // Given
    let controller = makeController()
    try await history.store(
      TransactionLog(
        identifier: "presentation",
        value: "{}",
        parentPresentationId: "parent",
        actionChannel: TransactionActionChannel.email.rawValue,
        registrationCheck: RecordedRegistrationCheck.notBoundToRequester.rawValue
      )
    )

    // When
    try await controller.log(transaction: presentation(id: "presentation"))

    // Then
    let stored = try await history.retrieve("presentation")
    XCTAssertNotEqual(stored.value, "{}")
    XCTAssertEqual(stored.parentPresentationId, "parent")
    XCTAssertEqual(stored.actionChannel, TransactionActionChannel.email.rawValue)
    XCTAssertEqual(stored.registrationCheck, RecordedRegistrationCheck.notBoundToRequester.rawValue)
  }

  func testLog_WhenTheEntryIsNoPresentation_ThenTakesNoOutcome() async throws {
    // Given
    let controller = makeController()
    await checks.record(.verified, for: "report")

    // When
    try await controller.log(
      transaction: .dpaReport(
        .init(transactionIdentifier: "report", time: Date(timeIntervalSince1970: 0), transactionResult: .completed)
      )
    )

    // Then
    let stored = try await history.retrieve("report")
    let kept = await checks.removeCheck(for: "report")
    XCTAssertNil(stored.registrationCheck)
    XCTAssertEqual(kept, .verified)
  }
}

private extension TestWalletKitTransactionLogController {

  func makeController() -> WalletKitTransactionLogControllerImpl {
    WalletKitTransactionLogControllerImpl(
      transactionLogStorageController: history,
      registrationCheckProvider: checks
    )
  }

  func presentation(id: String) -> TransactionEntry {
    .presentation(
      .init(
        transactionIdentifier: id,
        time: Date(timeIntervalSince1970: 0),
        transactionResult: .completed,
        listOfClaimsRequested: [],
        listOfClaimsPresented: []
      )
    )
  }
}
