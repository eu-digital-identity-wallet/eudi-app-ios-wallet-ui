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
import logic_core
import logic_resources
import logic_business
import logic_ui

public struct DocumentTabUIModel: Identifiable, Equatable, FilterableItemPayload {

  @EquatableNoop
  public var id: String

  public let value: Value
  public let listItem: ListItemData
}

public extension DocumentTabUIModel {

  struct Value: Equatable, Sendable {

    public struct RemoteImage: Equatable, Sendable {
      public static func == (lhs: RemoteImage, rhs: RemoteImage) -> Bool {
        return lhs.url == rhs.url
      }
      public let url: URL?
      public let placeholder: Image?
    }

    @EquatableNoop
    public var id: String

    public let heading: String
    public let title: String
    public let createdAt: Date
    public let expiresAt: String?
    public let hasExpired: Bool
    public let state: State
    public let image: RemoteImage?
    public let documentCategory: DocumentCategory
  }
}

public extension DocumentTabUIModel.Value {
  enum State: Equatable, Sendable {
    case issued
    case pending
    case failed
    case revoked
    case suspended

    public var isDeferred: Bool {
      switch self {
      case .pending, .failed:
        true
      case .issued, .revoked, .suspended:
        false
      }
    }
  }
}

extension DocClaimsDecodable {
  func transformToDocumentTabUi(
    with failedDocuments: [String] = [],
    categories: DocumentCategories,
    revocationStatus: DocumentRevocationStatus?,
    documentIsLowOnCredentials: Bool = false,
    usageCount: (remaining: Int?, total: Int?)? = nil,
    issuerLogoOrigins: IssuerLogoOrigins
  ) -> DocumentTabUIModel {
    let allowedIssuerLogo = self.issuerLogo?.allowedIssuerLogo(
      allowedOrigins: issuerLogoOrigins.origins(ofIssuer: self.credentialIssuerIdentifier)
    )
    let state: DocumentTabUIModel.Value.State = failedDocuments.contains(where: { $0 == self.id })
    ? .failed
    : (self is DeferrredDocument)
    ? .pending
    : revocationStatus == .suspended
    ? .suspended
    : revocationStatus != nil
    ? .revoked
    : .issued

    let expiresAt = self.getExpiryDate(
      parser: {
        Locale.current.localizedDateTime(
          date: $0,
          uiFormatter: "dd MMM yyyy"
        )
      }
    )
    return .init(
      id: self.id,
      value: .init(
        id: self.id,
        heading: self.issuerName,
        title: self.displayName.orEmpty,
        createdAt: self.createdAt,
        expiresAt: expiresAt,
        hasExpired: self.hasExpired,
        state: state,
        image: .init(
          url: allowedIssuerLogo,
          placeholder: Theme.shared.image.id
        ),
        documentCategory: categories.first(where: { $1.contains(self.documentTypeIdentifier) })?.key ?? .Other
      ),
      listItem: .init(
        id: self.id,
        mainContent: .text(.custom(displayName.orEmpty)),
        overlineText: .custom(issuerName),
        supportingText: supportingText(state, expiresAt),
        supportingTextColor: supportingColor(state),
        leadingContent: .remoteImage(
          url: allowedIssuerLogo,
          image: Theme.shared.image.id
        ),
        trailingContent: .textWithIcon(
          indicatorImage(state, documentIsLowOnCredentials: documentIsLowOnCredentials),
          indicatorImageColor(state, documentIsLowOnCredentials: documentIsLowOnCredentials),
          getUsageCount(usage: usageCount)
        ),
        trailingAccessibilityLabel: indicatorDescription(
          state,
          documentIsLowOnCredentials: documentIsLowOnCredentials
        )
      )
    )
  }

  func supportingText(
    _ state: DocumentTabUIModel.Value.State,
    _ expiresAt: String?
  ) -> LocalizableStringKey? {
    switch state {
    case .revoked:
      return .revoked
    case .suspended:
      return .suspended
    case .issued where hasExpired:
      return .expired
    case .issued:
      guard let expiresAt = expiry(expiresAt: expiresAt) else { return nil }
      return .custom(expiresAt)
    case .pending:
      return .pending
    case .failed:
      return .issuanceFailed
    }
  }

  func expiry(expiresAt: String?) -> String? {
    guard let expires = expiresAt else {
      return nil
    }
    return LocalizableStringKey.validUntil([expires]).toString.replacingOccurrences(of: "\n", with: "")
  }

  func supportingColor(
    _ state: DocumentTabUIModel.Value.State
  ) -> Color {
    if hasExpired {
      return Theme.shared.color.red
    }

    switch state {
    case .issued:
      return Theme.shared.color.secondaryLabel
    case .pending:
      return Theme.shared.color.warning
    case .failed, .revoked, .suspended:
      return Theme.shared.color.red
    }
  }

  func indicatorImageColor(
    _ state: DocumentTabUIModel.Value.State,
    documentIsLowOnCredentials: Bool
  ) -> Color {
    switch state {
    case .failed, .revoked, .suspended:
      return Theme.shared.color.red
    case .issued where hasExpired:
      return Theme.shared.color.red
    case .issued where documentIsLowOnCredentials:
      return Theme.shared.color.warning
    case .issued:
      return Theme.shared.color.accent
    case .pending:
      return Theme.shared.color.warning
    }
  }

  func indicatorImage(
    _ state: DocumentTabUIModel.Value.State,
    documentIsLowOnCredentials: Bool
  ) -> Image {
    if hasExpired {
      return Theme.shared.image.errorIndicator
    }

    if documentIsLowOnCredentials {
      return Theme.shared.image.errorIndicator
    }

    switch state {
    case .issued:
      return Theme.shared.image.chevronRight
    case .pending:
      return Theme.shared.image.clockIndicator
    case .failed, .revoked, .suspended:
      return Theme.shared.image.errorIndicator
    }
  }

  /// The meaning of the indicator, for VoiceOver, when no text of the row says it.
  func indicatorDescription(
    _ state: DocumentTabUIModel.Value.State,
    documentIsLowOnCredentials: Bool
  ) -> LocalizableStringKey? {
    guard state == .issued, !hasExpired, documentIsLowOnCredentials else { return nil }
    return .lowOnCredentialsIconDescription
  }

  func getUsageCount(usage: (remaining: Int?, total: Int?)? = nil) -> LocalizableStringKey {
    if let remaining = usage?.remaining?.string,
       let total = usage?.total?.string {
      .documentsListCredentialsUsageText([remaining, total])
    } else {
      .custom("")
    }
  }
}
