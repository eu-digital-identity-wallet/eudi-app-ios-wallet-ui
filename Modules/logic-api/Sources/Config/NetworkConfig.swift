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
import Foundation

/// The time limits of the app's HTTP session, which WalletKit uses too. They are the Android wallet's.
public protocol NetworkConfig: Sendable {

  /// Seconds a request may go without receiving data before it fails.
  var requestTimeout: TimeInterval { get }

  /// Seconds a request may take in all, so that a server that sends a little data now and then cannot hold the wallet.
  var resourceTimeout: TimeInterval { get }
}

struct NetworkConfigImpl: NetworkConfig {

  public let requestTimeout: TimeInterval = 30
  public let resourceTimeout: TimeInterval = 60
}
