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
import EudiWalletKit
import enum OpenID4VCI.CredentialIssuerMetadataError
import enum OpenID4VCI.FetchError
import enum OpenID4VCI.PostError
import enum OpenID4VCI.ValidationError
import struct OpenID4VCI.NetworkFailure

extension Error {

  /// How long an issuer that answered 429 asked the wallet to wait, from the `Retry-After` header: delta-seconds as
  /// sent, an HTTP-date converted to the time left. nil when the answer wasn't a 429 or carried no such header, which
  /// is also what an issuer that rate-limits without saying for how long gives. A `WalletError` is looked through, so a
  /// 429 WalletKit wrapped still gives its value up, and so are the errors OpenID4VCI wraps a 429 in when it reads the
  /// issuer's or the authorization server's metadata. The value is read as the issuer sent it; whether it is sane, and
  /// how long is too long to honour, is for the caller to decide (`DeferredIssuanceSchedule.cappedRetryAfter`).
  var retryAfter: TimeInterval? {

    if let postError = self as? PostError,
       case .tooManyRequests(_, let retryAfter, _) = postError {
      return retryAfter
    }

    if let fetchError = self as? FetchError,
       case .tooManyRequests(_, let retryAfter, _) = fetchError {
      return retryAfter
    }

    if let networkFailure = self as? NetworkFailure {
      return networkFailure.retryAfter
    }

    if let metadataError = self as? CredentialIssuerMetadataError,
       case .unableToFetchCredentialIssuerMetadata(let cause) = metadataError {
      return cause.retryAfter
    }

    if let validationError = self as? ValidationError,
       case .networkError(let networkFailure) = validationError {
      return networkFailure.retryAfter
    }

    if let walletError = self as? WalletError, let innerError = walletError.innerError {
      return innerError.retryAfter
    }

    return nil
  }
}
