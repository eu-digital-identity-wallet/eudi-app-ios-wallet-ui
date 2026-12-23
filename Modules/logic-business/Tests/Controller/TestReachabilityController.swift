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
import CoreBluetooth
import Network
@testable import logic_business
@testable import logic_test

final class TestReachabilityController: EudiTest {

  func testBleAvailability_WhenTheSystemReportsAState_ThenIsAvailableOnlyWhenBluetoothIsOn() {
    // Given
    let expected: [(state: CBManagerState, availability: Reachability.BleAvailibity)] = [
      (.poweredOn, .available),
      (.poweredOff, .disabled),
      (.unauthorized, .noPermission),
      (.unsupported, .unavailable),
      (.resetting, .unavailable),
      (.unknown, .unavailable)
    ]

    // Then
    for (state, availability) in expected {
      XCTAssertEqual(Reachability.BleAvailibity(state: state), availability, "state \(state.rawValue)")
    }
  }

  func testNetworkAvailability_WhenTheSystemReportsAStatus_ThenIsUnavailableOnlyWithoutAConnection() {
    // Given
    let expected: [(status: NWPath.Status, availability: Reachability.NetworkAvailability)] = [
      (.satisfied, .available),
      (.requiresConnection, .available),
      (.unsatisfied, .unavailable)
    ]

    // Then
    for (status, availability) in expected {
      XCTAssertEqual(Reachability.NetworkAvailability(status: status), availability, "status \(status)")
    }
  }
}
