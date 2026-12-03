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
import OpenID4VCI
import logic_business

extension Array where Element == Display {

  /// The name the issuer published for `uiCulture`, its first name when it published none for that language, and
  /// `fallback` when it published no name at all.
  ///
  /// These entries come from the issuer's live metadata, which the Add document screen fetches, so they are
  /// OpenID4VCI's own `Display` and their language is read from `locale`. A document already in the wallet is named
  /// by wallet-kit instead, from the metadata stored beside it.
  func getName(uiCulture: String?, fallback: String) -> String {
    localizedElement(uiCulture: uiCulture) { $0.locale?.identifier }?.name ?? fallback
  }
}
