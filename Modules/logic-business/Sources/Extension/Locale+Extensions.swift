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

public extension Locale {

  static let serviceDateFormatters = [
    "yyyy-MM-dd'T'HH:mm:ss.SSS",
    "yyyy-MM-dd'T'HH:mm:ss",
    "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
    "yyyy-MM-dd'T'HH:mm:ssZ",
    "yyyy-MM-dd",
    "dd/MM/yyyy"
  ]

  /// Reads the formats above as they are written, whatever calendar and clock the device uses.
  private static let serviceDateLocale = Locale(identifier: "en_US_POSIX")

  /// The language is read without the dependency container, which belongs to the main actor, because dates are formatted
  /// on other actors too. `PrefsControllerImpl` holds no state.
  var userSelectedLocale: Locale {
    Locale(identifier: PrefsControllerImpl().getUserLocale())
  }

  var systemLanguageCode: String? {
    Locale.preferredLanguages.first?
      .components(separatedBy: "-")
      .first
  }

  func localizedDateTime(
    date: String,
    uiFormatter: String,
    formatters: [String] = serviceDateFormatters
  ) -> String {

    let dateFormatter = DateFormatter()
    dateFormatter.dateFormat = uiFormatter
    dateFormatter.locale = userSelectedLocale

    return parseDate(date: date, uiFormatter: dateFormatter, formatters: formatters)
  }

  func localizedDateTime(
    date: String,
    formatters: [String] = serviceDateFormatters,
    dateStyle: DateFormatter.Style = .short,
    timeStyle: DateFormatter.Style = .none
  ) -> String {

    let dateFormatter = DateFormatter()
    dateFormatter.dateStyle = dateStyle
    dateFormatter.timeStyle = timeStyle
    dateFormatter.locale = userSelectedLocale

    return parseDate(date: date, uiFormatter: dateFormatter, formatters: formatters)
  }

  func localizedDateTime(
    date: Date,
    uiFormatter: String
  ) -> String {
    let dateFormatter = DateFormatter()
    dateFormatter.dateFormat = uiFormatter
    dateFormatter.locale = userSelectedLocale
    return dateFormatter.string(from: date)
  }

  func parseDate(
    date: String,
    formatters: [String] = serviceDateFormatters
  ) -> Date? {
    let parseDateFormatter = DateFormatter()
    parseDateFormatter.locale = Self.serviceDateLocale
    for formatter in formatters {
      parseDateFormatter.dateFormat = formatter
      if let normalDate = parseDateFormatter.date(from: date) {
        return normalDate
      }
    }
    return nil
  }

  private func parseDate(
    date: String,
    uiFormatter: DateFormatter,
    formatters: [String] = serviceDateFormatters
  ) -> String {
    guard let parsedDate = parseDate(date: date, formatters: formatters) else {
      return date
    }
    return uiFormatter.string(from: parsedDate)
  }
}
