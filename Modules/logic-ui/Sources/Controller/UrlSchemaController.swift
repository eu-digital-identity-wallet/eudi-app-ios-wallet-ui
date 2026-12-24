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

protocol UrlSchemaController: Sendable {
  func retrieveSchemas(with type: String) -> [String]
}

final class UrlSchemaControllerImpl: UrlSchemaController {

  private let schemas: [String]

  /// `infoDictionary` is the app's `Info.plist`; the schemes of every entry in `CFBundleURLTypes` count.
  init(infoDictionary: [String: Any]? = Bundle.main.infoDictionary) {
    let types = infoDictionary?["CFBundleURLTypes"] as? [[String: Any]] ?? []
    self.schemas = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
  }

  func retrieveSchemas(with type: String) -> [String] {
    schemas.filter { $0.contains(type) }
  }
}
