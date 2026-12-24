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

public struct DeepLink {}

public extension DeepLink {
  struct Executable: Equatable, Sendable {

    public let link: URLComponents
    public let plainUrl: URL
    public let action: DeepLink.Action
  }
}

extension DeepLink {
  /// The answer of a signing service: the code of the authorization, and the state it belongs to.
  struct RqesAuthorization: Equatable, Sendable {

    let code: String
    let state: String
  }
}

extension DeepLink.Executable {
  /// The answer of the signing service in this link, or nil when its code or its state is missing. The signing SDK
  /// compares the state with the authorization it waits for, so a link of another app or web page does not count.
  var rqesAuthorization: DeepLink.RqesAuthorization? {
    guard
      let code = link.queryItems?.first(where: { $0.name == "code" })?.value,
      let state = link.queryItems?.first(where: { $0.name == "state" })?.value
    else {
      return nil
    }
    return .init(code: code, state: state)
  }
}

public extension DeepLink {
  enum Action: String, Equatable, Sendable {

    case openid4vp
    case credential_offer
    case haip_vci
    case haip_vp
    case eu_eaap
    case rqes

    private var name: String {
      return rawValue.replacingOccurrences(of: "_", with: "-")
    }

    private func getSchemas(
      with urlSchemaController: UrlSchemaController
    ) -> [String] {
      return urlSchemaController.retrieveSchemas(with: name)
    }

    /// The wallet flow a link of `scheme` starts, or nil when it starts none. Such a link is not handled at
    /// all, as on Android, so it can neither be opened nor replace a link kept for after login.
    static func parseType(
      with scheme: String,
      and urlSchemaController: UrlSchemaController
    ) -> Action? {
      switch scheme {
      case _ where openid4vp.getSchemas(with: urlSchemaController).contains(scheme),
        _ where haip_vp.getSchemas(with: urlSchemaController).contains(scheme),
        _ where eu_eaap.getSchemas(with: urlSchemaController).contains(scheme):
        return .openid4vp
      case _ where credential_offer.getSchemas(with: urlSchemaController).contains(scheme),
        _ where haip_vci.getSchemas(with: urlSchemaController).contains(scheme):
        return .credential_offer
      case _ where rqes.getSchemas(with: urlSchemaController).contains(scheme):
        return .rqes
      default:
        return nil
      }
    }
  }
}
