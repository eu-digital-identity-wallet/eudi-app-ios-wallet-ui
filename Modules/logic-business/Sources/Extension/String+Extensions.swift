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

public extension String {
  func capitalizedFirst() -> String {
    guard let firstCharacter = self.first else { return "" }
    return firstCharacter.uppercased() + self.dropFirst().lowercased()
  }
}

public extension String? {
  var orEmpty: String {
    guard let self = self else {
      return ""
    }
    return self
  }
  func ifNilOrEmpty(_ fallback: () -> String) -> String {
    guard let self = self, !self.isEmpty else {
      return fallback()
    }
    return self
  }
}

public extension String {
  func padded(toWidth width: Int, withPad pad: String = " ", startingAt start: Int = 0) -> String {
    let padLength = width - self.count
    guard padLength > 0 else { return self }

    let padding = String(repeating: pad, count: padLength)
    return padding + self
  }

  func padded(withPad pad: String = " ", padLength: Int) -> String {
    guard padLength > 0 else { return self }

    let padding = String(repeating: pad, count: padLength)
    return self + padding
  }
}

public extension String {
  var valueFromBundle: String {
    Bundle.main.infoDictionary?[self] as? String ?? ""
  }

  var optionalValueFromBundle: String? {
    guard let value = Bundle.main.infoDictionary?[self] as? String, !value.isEmpty else {
      return nil
    }
    return value
  }
}

public extension String? {

  func isNilOrEmpty() -> Bool {
    return self == nil || self?.isEmpty == true
  }

}

public extension String {
  func toCompatibleUrl() -> URL? {
    guard let decoded = self.removingPercentEncoding else { return nil }
    return if let url = URL(string: decoded) {
      url
    } else if let encodedString = decoded.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed), let url = URL(string: encodedString) {
      url
    } else {
      nil
    }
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
