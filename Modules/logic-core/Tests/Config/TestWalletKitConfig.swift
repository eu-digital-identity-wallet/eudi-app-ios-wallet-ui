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
import logic_business
@testable import logic_core
@testable import logic_test

final class TestWalletKitConfig: EudiTest {

  private actor StubTransactionLogger: TransactionLogger {
    func log(transaction: TransactionEntry) async throws {}
  }

  func testDocumentsCategories_WhenTheEhicIsAnSdJwtVc_ThenItIsInHealth() {
    // Given
    let config = WalletKitConfigImpl(
      configLogic: MockConfigLogic(),
      transactionLogger: StubTransactionLogger(),
      walletKitAttestationProvider: MockWalletKitAttestationProvider(),
      prefsController: MockPrefsController()
    )

    // When
    let health = config.documentsCategories[.Health] ?? []

    // Then
    XCTAssertTrue(health.contains(.other(formatType: "urn:eudi:ehic:1")))
  }

  func testLogFileName_WhenTheBuildIsDebug_ThenWritesTheLogFile() {
    // When
    let fileName = WalletKitConfigImpl.logFileName(for: .DEBUG)

    // Then
    XCTAssertEqual(fileName, WalletKitConfigImpl.debugLogFileName)
  }

  func testLogFileName_WhenTheBuildIsRelease_ThenWritesNoLogFile() {
    // When
    let fileName = WalletKitConfigImpl.logFileName(for: .RELEASE)

    // Then
    XCTAssertNil(fileName)
  }

  func testDeferredIssuanceConfig_WhenNotOverridden_ThenWaitsFiveSecondsAndRetriesAfterThirty() {
    // Given
    let config = WalletKitConfigImpl(
      configLogic: MockConfigLogic(),
      transactionLogger: StubTransactionLogger(),
      walletKitAttestationProvider: MockWalletKitAttestationProvider(),
      prefsController: MockPrefsController()
    )

    // When
    let deferredIssuanceConfig = config.deferredIssuanceConfig

    // Then
    XCTAssertEqual(deferredIssuanceConfig, DeferredIssuanceConfig(initialPollingDelaySeconds: 5, failureRetryDelaySeconds: 30))
  }

  func testDocumentIssuanceConfig_WhenNotOverridden_ThenReIssuesADayBeforeTheEndOrWithTwoCopiesLeft() {
    for variant in [AppBuildVariant.DEV, .DEMO] {
      // Given
      let configLogic = MockConfigLogic()
      stub(configLogic) { mock in
        when(mock.appBuildVariant.get).thenReturn(variant)
      }
      let config = WalletKitConfigImpl(
        configLogic: configLogic,
        transactionLogger: StubTransactionLogger(),
        walletKitAttestationProvider: MockWalletKitAttestationProvider(),
        prefsController: MockPrefsController()
      )

      // When
      let issuanceConfig = config.documentIssuanceConfig

      // Then
      XCTAssertEqual(issuanceConfig.credentialOptions(for: nil).reissueTriggerLifetimeLeft, 86_400)
      XCTAssertEqual(issuanceConfig.credentialOptions(for: .mDocPid).reissueTriggerUnused, 2)
      XCTAssertEqual(issuanceConfig.credentialOptions(for: .sdJwtPid).reissueTriggerUnused, 2)
    }
  }
}
