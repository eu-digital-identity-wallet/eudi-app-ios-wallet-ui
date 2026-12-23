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
import CoreBluetooth
import Network
import UIKit

public protocol ReachabilityController: Sendable {
  /// Whether the wallet can use Bluetooth now. The first call asks the user for the permission.
  func getBleAvailibity() async -> Reachability.BleAvailibity
  /// Whether the device has a network connection now.
  func getNetworkAvailability() async -> Reachability.NetworkAvailability
  @MainActor func openBleSettings()
}

final actor ReachabilityControllerImpl: ReachabilityController {

  func getBleAvailibity() async -> Reachability.BleAvailibity {
    let (states, continuation) = AsyncStream.makeStream(of: CBManagerState.self)
    let delegate = BluetoothStateDelegate(continuation: continuation)
    let central = CBCentralManager(delegate: delegate, queue: nil)
    let state = await states.first { $0 != .unknown && $0 != .resetting }
    return withExtendedLifetime((central, delegate)) {
      Reachability.BleAvailibity(state: state ?? .unknown)
    }
  }

  func getNetworkAvailability() async -> Reachability.NetworkAvailability {
    let path = await NWPathMonitor().first { _ in true }
    return Reachability.NetworkAvailability(status: path?.status ?? .unsatisfied)
  }

  @MainActor func openBleSettings() {
    if let settings = URL(string: UIApplication.openSettingsURLString) {
      UIApplication.shared.open(settings, options: [:])
    }
  }
}

/// Passes on the states of a `CBCentralManager`, which holds its delegate weakly.
private final class BluetoothStateDelegate: NSObject, CBCentralManagerDelegate {

  private let continuation: AsyncStream<CBManagerState>.Continuation

  init(continuation: AsyncStream<CBManagerState>.Continuation) {
    self.continuation = continuation
  }

  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    continuation.yield(central.state)
  }
}

public struct Reachability {}

public extension Reachability {
  enum BleAvailibity: Equatable, Sendable {
    case available
    case noPermission
    case disabled
    case unavailable
  }

  enum NetworkAvailability: Equatable, Sendable {
    case available
    case unavailable
  }
}

extension Reachability.BleAvailibity {
  init(state: CBManagerState) {
    self = switch state {
    case .poweredOn: .available
    case .poweredOff: .disabled
    case .unauthorized: .noPermission
    case .unknown, .resetting, .unsupported: .unavailable
    @unknown default: .unavailable
    }
  }
}

extension Reachability.NetworkAvailability {
  /// `requiresConnection` counts as available, because a request can bring the connection up, as with a VPN on demand.
  init(status: NWPath.Status) {
    self = switch status {
    case .satisfied, .requiresConnection: .available
    case .unsatisfied: .unavailable
    @unknown default: .unavailable
    }
  }
}
