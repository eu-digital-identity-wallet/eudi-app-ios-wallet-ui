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
import logic_resources

/// The heading a transaction stands under in the history.
public enum TransactionCategory: Hashable, Equatable, Sendable {

  case today
  case thisWeek
  /// A month before this week, with its name and its place among the months. Both are read once, so the heading
  /// stays the same when the phone changes its time zone.
  case month(name: String, order: Int)

  public var title: LocalizableStringKey {
    switch self {
    case .today:
      return .today
    case .thisWeek:
      return .thisWeek
    case .month(let name, _):
      return .custom(name)
    }
  }

  public var order: Int {
    switch self {
    case .today:
      return Int.max - 2
    case .thisWeek:
      return Int.max - 3
    case .month(_, let order):
      return order
    }
  }

  public static func category(for date: Date, now: Date) -> TransactionCategory {
    if date.isToday(now: now) {
      return .today
    } else if date.isThisWeek(now: now) {
      return .thisWeek
    } else {
      return .month(name: date.formattedMonthYear(), order: date.monthYearOrder)
    }
  }
}
