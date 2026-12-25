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

/// The days that the date pickers of a filter offer. The limits follow the entries of the list, but a saved choice
/// stays inside them after its entries were deleted.
struct FilterDateLimits: Equatable {
  let startDate: ClosedRange<Date>
  let endDate: ClosedRange<Date>

  init(
    chosenStartDate: Date,
    chosenEndDate: Date,
    minStartDate: Date,
    maxEndDate: Date
  ) {
    self.startDate = min(minStartDate, chosenStartDate, chosenEndDate)...chosenEndDate
    self.endDate = chosenStartDate...max(maxEndDate, chosenStartDate, chosenEndDate)
  }
}
