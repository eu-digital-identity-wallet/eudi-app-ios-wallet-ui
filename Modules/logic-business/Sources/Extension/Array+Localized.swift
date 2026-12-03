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

public extension Collection {

  /// The element published for `uiCulture`, as the Android wallet's `getLocalizedValue`.
  ///
  /// Issuer metadata carries one entry for each locale it was published in: a document's and an issuer's `display`,
  /// a claim's `display`, the purpose and service description of a registration certificate. Those are separate
  /// types, so each caller reads an entry's language itself through `language`, as a language tag such as `en`,
  /// `en-US` or `zh-Hant-TW`. Only the tag's language is compared, so a wallet showing English is served the entry
  /// an issuer published as `en-US`, and the comparison ignores case.
  ///
  /// The first entry comes back when none carries the language, because that is what every locale lookup in the
  /// ecosystem falls back to, and when `uiCulture` is `nil`, which states no preference. `nil` comes back only for
  /// an empty collection, so a caller that has entries always has one to show.
  ///
  /// Returning the entry rather than one of its values is what keeps an issuer's name and logo on the same entry:
  /// both are read from the element this returns, instead of each running its own lookup.
  func localizedElement(
    uiCulture: String?,
    language: (Element) -> String?
  ) -> Element? {
    guard let languageCode = uiCulture?.languageCode else { return first }
    return first { language($0)?.languageCode == languageCode } ?? first
  }
}

public extension Optional where Wrapped: Collection {

  /// The element published for `uiCulture`, or `nil` when there is no collection, so that metadata the issuer left
  /// out is read the same way as metadata that carries no matching entry.
  func localizedElement(
    uiCulture: String?,
    language: (Wrapped.Element) -> String?
  ) -> Wrapped.Element? {
    guard let self else { return nil }
    return self.localizedElement(uiCulture: uiCulture, language: language)
  }
}

public extension String {

  /// The language of this language tag, without its region or script and lowercased: `en` for `en`, `en-US`,
  /// `en_US` and `EN-us`, `zh` for `zh-Hant-TW`. `nil` when the tag names no language.
  ///
  /// `Locale` does the parsing, as wallet-kit's own lookup does, so a tag written with either separator and in any
  /// case reaches the same language.
  var languageCode: String? {
    Locale(identifier: self).language.languageCode?.identifier
  }
}
