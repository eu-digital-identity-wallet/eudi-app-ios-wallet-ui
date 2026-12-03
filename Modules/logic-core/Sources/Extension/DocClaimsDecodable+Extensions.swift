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
import SwiftUI
import MdocDataModel18013
import logic_business
import logic_resources

public extension DocClaimsDecodable {

  /// What the issuer published about itself in the language the wallet shows, or its first entry when it published
  /// nothing for that language. The name and the logo are both read from this one entry, so an issuer that
  /// publishes a different logo per language cannot be shown under one language's name with another's logo.
  private var localizedIssuerDisplay: DisplayMetadata? {
    issuerDisplay.localizedElement(uiCulture: Locale.current.systemLanguageCode) { $0.localeIdentifier }
  }

  var issuerName: String {
    localizedIssuerDisplay?.name ?? LocalizableStringKey.unknown.toString
  }

  var issuerLogo: URL? {
    localizedIssuerDisplay?.logo?.uri
  }

  var documentTypeIdentifier: DocumentTypeIdentifier {
    DocumentTypeIdentifier(rawValue: docType)
  }

  func getExpiryDate(parser: (Date) -> String) -> String? {
    if let expiryDate = expiryDateValue {
      return parser(expiryDate)
    } else {
      return nil
    }
  }

  var hasExpired: Bool {
    guard let value = expiryDateValue else {
      return false
    }
    return value < Date.now
  }

  func getBearersName() -> (first: String, last: String)? {
    var name: (first: String, last: String)?

    let firstName = self.docClaims.first(where: { $0.name == DocumentJsonKeys.FIRST_NAME })?.stringValue
    let lastName = self.docClaims.first(where: { $0.name == DocumentJsonKeys.LAST_NAME })?.stringValue

    if let firstName, let lastName {
      name = (firstName, lastName)
    }

    return name
  }

  func getPortrait() -> Image? {
    var image: Image?

    let uiImage = self.docClaims.first(where: { $0.name == DocumentJsonKeys.PORTRAIT })?.dataValue.boundedImage

    if let uiImage {
      image = Image(uiImage: uiImage)
    }

    return image
  }

  private var expiryDateValue: Date? {
    self.validUntil
  }
}
