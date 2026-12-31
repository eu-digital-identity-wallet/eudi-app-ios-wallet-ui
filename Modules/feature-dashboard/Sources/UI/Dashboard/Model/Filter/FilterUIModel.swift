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
import logic_business

public struct FilterUISection: Sendable, Identifiable {
  public let id: String
  public let filters: [FilterUIItem]
  public let sectionTitle: String
}

public struct FilterUIItem: Sendable, Identifiable {
  public let id: String
  public let title: String
  public let selected: Bool
  public let startDate: Date?
  public let endDate: Date?
  public let filterAction: FilterAction
  public let filterSectionType: FilterElementType

  init(
    id: String,
    title: String,
    selected: Bool,
    startDate: Date? = nil,
    endDate: Date? = nil,
    filterAction: FilterAction,
    filterSectionType: FilterElementType
  ) {
    self.id = id
    self.title = title
    self.selected = selected
    self.startDate = startDate
    self.endDate = endDate
    self.filterAction = filterAction
    self.filterSectionType = filterSectionType
  }
}
