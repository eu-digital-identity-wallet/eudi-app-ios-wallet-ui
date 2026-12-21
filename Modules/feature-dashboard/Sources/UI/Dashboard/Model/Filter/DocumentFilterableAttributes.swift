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
import logic_business

struct DocumentFilterableAttributes: FilterableAttributes {
  let sortingKey: String
  let searchTags: [String]
  let issuedDate: Date?
  let expiryDate: Date?
  /// The issuer's `credential_issuer` identifier, or `FilterIds.FILTER_BY_ISSUER_UNKNOWN` when the document carries
  /// none. The issuer filter matches on this rather than on `issuerName`, which is metadata the issuer translates and
  /// two issuers can publish alike.
  let issuerId: String
  /// What the issuer is called in the language the wallet shows, for search and as what the filter's label is built
  /// from; the label itself falls back to `unknown` when this is blank or the issuer published no identifier.
  let issuerName: String
  let name: String?
  let category: String?
  let isRevoked: Bool

  init(
    sortingKey: String,
    searchTags: [String],
    issuedDate: Date? = nil,
    expiryDate: Date? = nil,
    issuerId: String,
    issuerName: String,
    name: String? = nil,
    category: String? = nil,
    isRevoked: Bool = false
  ) {
    self.sortingKey = sortingKey
    self.searchTags = searchTags
    self.issuedDate = issuedDate
    self.expiryDate = expiryDate
    self.issuerId = issuerId
    self.issuerName = issuerName
    self.name = name
    self.category = category
    self.isRevoked = isRevoked
  }
}
