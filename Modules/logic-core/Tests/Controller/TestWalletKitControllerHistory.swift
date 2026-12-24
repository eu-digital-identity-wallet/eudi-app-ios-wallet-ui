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

/// The history entries the user acts on: deleting one, and the requests made from a presentation.
final class TestWalletKitControllerHistory: EudiTest {

  func testDeleteTransactionLog_WhenThePresentationHasActions_ThenTheyAreDeletedBeforeIt() async throws {
    // Given
    let history = StubTransactionLogStorageController([
      try presentationLog(id: "presentation"),
      try reportLog(id: "report", parent: "presentation"),
      try reportLog(id: "deletion-request", parent: "presentation"),
      try reportLog(id: "other-report", parent: "other-presentation")
    ])

    // When
    try await makeController(history: history).deleteTransactionLog(with: "presentation")

    // Then
    let deleted = await history.deletedIdentifiers
    let remaining = await history.logs.map(\.identifier)
    XCTAssertEqual(deleted, ["report", "deletion-request", "presentation"])
    XCTAssertEqual(remaining, ["other-report"])
  }

  func testDeleteTransactionLog_WhenTheActionsCannotBeRead_ThenTheEntryIsStillDeleted() async throws {
    // Given
    let history = StubTransactionLogStorageController(
      [try presentationLog(id: "presentation")],
      failure: .itemNotFound
    )

    // When
    try await makeController(history: history).deleteTransactionLog(with: "presentation")

    // Then
    let deleted = await history.deletedIdentifiers
    XCTAssertEqual(deleted, ["presentation"])
  }

  func testFetchPresentationActions_WhenThereAreSeveral_ThenReturnsThatPresentationsNewestFirst() async throws {
    // Given
    let history = StubTransactionLogStorageController([
      try reportLog(id: "oldest", parent: "presentation", secondsLater: 1),
      try reportLog(id: "newest", parent: "presentation", secondsLater: 3),
      try reportLog(id: "middle", parent: "presentation", secondsLater: 2),
      try reportLog(id: "other", parent: "other-presentation", secondsLater: 4)
    ])

    // When
    let actions = try await makeController(history: history).fetchPresentationActions(parentPresentationId: "presentation")

    // Then
    XCTAssertEqual(actions.map(\.id), ["newest", "middle", "oldest"])
  }

  func testRecordDataDeletionRequest_WhenThePresentationIsStored_ThenIsKeptUnderItWithItsChannel() async throws {
    // Given
    let history = StubTransactionLogStorageController([try presentationLog(id: "presentation")])
    let controller = makeController(history: history)

    // When
    try await controller.recordDataDeletionRequest(for: presentation(id: "presentation"), contactUrl: mailAddress)

    // Then
    let actions = try await controller.fetchPresentationActions(parentPresentationId: "presentation")
    guard case .dataDeletionRequest(let request)? = actions.first else {
      return XCTFail("Expected a data deletion request, got \(actions)")
    }
    XCTAssertEqual(actions.count, 1)
    XCTAssertEqual(request.parentPresentationId, "presentation")
    XCTAssertEqual(request.channel, .email)
  }

  func testRecordDpaReport_WhenThePresentationIsStored_ThenIsKeptUnderItWithItsChannel() async throws {
    // Given
    let history = StubTransactionLogStorageController([try presentationLog(id: "presentation")])
    let controller = makeController(history: history)

    // When
    try await controller.recordDpaReport(for: presentation(id: "presentation"), contactUrl: mailAddress)

    // Then
    let actions = try await controller.fetchPresentationActions(parentPresentationId: "presentation")
    guard case .dpaReport(let report)? = actions.first else {
      return XCTFail("Expected a report to the authority, got \(actions)")
    }
    XCTAssertEqual(actions.count, 1)
    XCTAssertEqual(report.parentPresentationId, "presentation")
    XCTAssertEqual(report.channel, .email)
  }

  func testRecordDpaReport_WhenThePresentationIsNoLongerStored_ThenRecordsNothing() async {
    // Given
    let history = StubTransactionLogStorageController()

    // When
    let error = await recordingError(history: history, parentId: "presentation")

    // Then
    let stored = await history.logs
    XCTAssertEqual(error, .unableToRecordTransactionAction)
    XCTAssertTrue(stored.isEmpty)
  }

  func testRecordDpaReport_WhenTheEntryIsAnActionItself_ThenRecordsNothing() async throws {
    // Given
    let action = TransactionLog(
      identifier: "action",
      value: try presentationLog(id: "action").value,
      parentPresentationId: "presentation"
    )
    let history = StubTransactionLogStorageController([action])

    // When
    let error = await recordingError(history: history, parentId: "action")

    // Then
    let stored = await history.logs.map(\.identifier)
    XCTAssertEqual(error, .unableToRecordTransactionAction)
    XCTAssertEqual(stored, ["action"])
  }

  func testRecordDpaReport_WhenTheEntryIsNoPresentation_ThenRecordsNothing() async throws {
    // Given
    let history = StubTransactionLogStorageController([try reportLog(id: "report", parent: nil)])

    // When
    let error = await recordingError(history: history, parentId: "report")

    // Then
    let stored = await history.logs.map(\.identifier)
    XCTAssertEqual(error, .unableToRecordTransactionAction)
    XCTAssertEqual(stored, ["report"])
  }

  func testRecordDpaReport_WhenThePresentationHasNoIdentifier_ThenRecordsNothing() async throws {
    // Given
    let history = StubTransactionLogStorageController([try presentationLog(id: "")])

    // When
    let error = await recordingError(history: history, parentId: "")

    // Then
    let stored = await history.logs.map(\.identifier)
    XCTAssertEqual(error, .unableToRecordTransactionAction)
    XCTAssertEqual(stored, [""])
  }
}

private extension TestWalletKitControllerHistory {

  var mailAddress: URL {
    URL(string: "mailto:privacy@verifier.example")!
  }

  func makeController(history: StubTransactionLogStorageController) -> WalletKitControllerImpl {
    TestWalletKitControllerOffer.makeController(
      issuer: "https://issuer.example",
      deferredIssuanceStorageController: StubDeferredIssuanceStorageController(),
      transactionLogStorageController: history
    )
  }

  /// The error of a report made from the presentation `parentId`.
  func recordingError(history: StubTransactionLogStorageController, parentId: String) async -> WalletCoreError? {
    do {
      try await makeController(history: history).recordDpaReport(for: presentation(id: parentId), contactUrl: mailAddress)
      return nil
    } catch {
      return error as? WalletCoreError
    }
  }

  func presentation(id: String) -> TransactionLogDomain.Presentation {
    TransactionLogDomain.Presentation(
      id: id,
      time: Date(timeIntervalSince1970: 0),
      result: .completed,
      party: InteractingPartyDomain(name: "Verifier", identifier: nil, contacts: []),
      intermediary: nil,
      registration: nil,
      claimsRequested: [],
      claimsPresented: []
    )
  }

  func presentationLog(id: String) throws -> TransactionLog {
    let entry = TransactionEntry.presentation(
      .init(
        transactionIdentifier: id,
        time: Date(timeIntervalSince1970: 0),
        transactionResult: .completed,
        listOfClaimsRequested: [],
        listOfClaimsPresented: []
      )
    )
    return try entry.toTransactionLogStorage(parentPresentationId: nil)
  }

  func reportLog(id: String, parent: String?, secondsLater: TimeInterval = 0) throws -> TransactionLog {
    let entry = TransactionEntry.dpaReport(
      .init(
        transactionIdentifier: id,
        time: Date(timeIntervalSince1970: secondsLater),
        transactionResult: .completed
      )
    )
    return try entry.toTransactionLogStorage(parentPresentationId: parent)
  }
}
