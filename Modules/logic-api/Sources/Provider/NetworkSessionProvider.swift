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

public protocol NetworkSessionProvider: Sendable {
  var urlSession: URLSession { get }
}

/// The app's HTTP session, also handed to WalletKit. It keeps no cookies and no disk cache, so a cookie one relying
/// party sets is never sent to another and nothing links the wallet's sessions across launches, which batched
/// one-time credentials depend on. WalletKit also uses this session to fetch SD-JWT issuer keys when a credential
/// carries no issuer certificate chain, and copies its settings, without the URL cache and credential storage, for the
/// status list requests behind document status and relying party registration certificate checks.
final class NetworkSessionProviderImpl: NetworkSessionProvider {

  let urlSession: URLSession

  init(networkConfig: NetworkConfig) {
    self.urlSession = URLSession(configuration: Self.makeConfiguration(networkConfig: networkConfig))
  }

  /// An ephemeral configuration that neither stores nor sends cookies, keeps no response cache and ends a request at
  /// the time limits of `networkConfig`.
  static func makeConfiguration(networkConfig: NetworkConfig) -> URLSessionConfiguration {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.httpCookieStorage = nil
    configuration.httpCookieAcceptPolicy = .never
    configuration.httpShouldSetCookies = false
    configuration.urlCache = nil
    configuration.timeoutIntervalForRequest = networkConfig.requestTimeout
    configuration.timeoutIntervalForResource = networkConfig.resourceTimeout
    return configuration
  }
}
