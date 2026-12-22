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
import XCTest
import EudiWalletKit
import enum OpenID4VCI.CredentialIssuerMetadataError
import enum OpenID4VCI.FetchError
import enum OpenID4VCI.PostError
import enum OpenID4VCI.ValidationError
import struct OpenID4VCI.NetworkFailure
@testable import logic_core
@testable import logic_test

final class TestErrorRetryAfter: EudiTest {

  private let endpoint = URL(string: "https://issuer.example/deferred")!

  func testRetryAfter_WhenTheIssuerRateLimitsAPost_ThenGivesTheSecondsItAsked() {
    // Given
    let error: any Error = PostError.tooManyRequests(endpoint, retryAfter: 120, nil)

    // Then
    XCTAssertEqual(error.retryAfter, 120)
  }

  func testRetryAfter_WhenTheIssuerRateLimitsAFetch_ThenGivesTheSecondsItAsked() {
    // Given
    let error: any Error = FetchError.tooManyRequests(endpoint, retryAfter: 90, nil)

    // Then
    XCTAssertEqual(error.retryAfter, 90)
  }

  /// Typed as `Error`, so the value is read the way the wallet reads it and not off `NetworkFailure`'s own property.
  func testRetryAfter_WhenTheFailureIsANetworkFailure_ThenGivesItsRetryAfter() {
    // Given
    let error: any Error = NetworkFailure(
      stage: .POST,
      url: endpoint,
      statusCode: 429,
      retryAfter: 300
    )

    // Then
    XCTAssertEqual(error.retryAfter, 300)
  }

  func testRetryAfter_WhenTheIssuerRateLimitsWithoutSayingHowLong_ThenGivesNothing() {
    // Given
    let post: any Error = PostError.tooManyRequests(endpoint, retryAfter: nil, nil)
    let fetch: any Error = FetchError.tooManyRequests(endpoint, retryAfter: nil, nil)

    // Then
    XCTAssertNil(post.retryAfter)
    XCTAssertNil(fetch.retryAfter)
  }

  func testRetryAfter_WhenWalletKitWrappedTheRateLimit_ThenLooksThroughTheWrapper() {
    // Given
    let error: any Error = WalletError(
      description: "",
      code: .issuanceRequestFailed,
      innerError: PostError.tooManyRequests(endpoint, retryAfter: 45, nil)
    )

    // Then
    XCTAssertEqual(error.retryAfter, 45)
  }

  func testRetryAfter_WhenTheIssuerRateLimitsItsMetadata_ThenGivesTheSecondsItAsked() {
    // Given
    let issuerMetadata: any Error = WalletError(
      description: "",
      code: .issuerMetadataResolutionFailed,
      innerError: CredentialIssuerMetadataError.unableToFetchCredentialIssuerMetadata(
        cause: FetchError.tooManyRequests(endpoint, retryAfter: 60, nil)
      )
    )
    let serverMetadata: any Error = ValidationError.networkError(
      NetworkFailure(stage: .GET, url: endpoint, statusCode: 429, retryAfter: 75)
    )

    // Then
    XCTAssertEqual(issuerMetadata.retryAfter, 60)
    XCTAssertEqual(serverMetadata.retryAfter, 75)
  }

  func testRetryAfter_WhenTheWrappedErrorIsNotARateLimit_ThenGivesNothing() {
    // Given
    let error: any Error = WalletError(
      description: "",
      code: .issuanceRequestFailed,
      innerError: PostError.networkError(URLError(.notConnectedToInternet))
    )

    // Then
    XCTAssertNil(error.retryAfter)
  }

  func testRetryAfter_WhenTheFailureIsAnythingElse_ThenGivesNothing() {
    // Given
    let errors: [any Error] = [
      PostError.invalidStatusCode(endpoint, 503, nil),
      PostError.requestError(404, URLError(.cannotParseResponse)),
      FetchError.networkError(URLError(.timedOut)),
      CredentialIssuerMetadataError.missingSignedMetadata,
      ValidationError.error(reason: ""),
      URLError(.notConnectedToInternet),
      WalletCoreError.unableFetchDocument
    ]

    // Then
    for error in errors {
      XCTAssertNil(error.retryAfter, "\(error)")
    }
  }
}
