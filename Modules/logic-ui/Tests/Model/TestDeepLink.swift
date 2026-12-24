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
@testable import logic_ui
@testable import logic_test

final class TestDeepLink: EudiTest {

  func testRqesAuthorization_WhenTheLinkHasACodeAndAState_ThenReturnsBoth() throws {
    // When
    let authorization = try makeExecutable("rqes://oauth/callback?code=abc&state=xyz").rqesAuthorization

    // Then
    XCTAssertEqual(authorization, .init(code: "abc", state: "xyz"))
  }

  func testRqesAuthorization_WhenTheCodeOrTheStateIsMissing_ThenReturnsNothing() throws {
    // Then
    for link in ["rqes://oauth/callback?code=abc", "rqes://oauth/callback?state=xyz", "rqes://oauth/callback"] {
      XCTAssertNil(try makeExecutable(link).rqesAuthorization, link)
    }
  }
}

private extension TestDeepLink {
  func makeExecutable(_ link: String) throws -> DeepLink.Executable {
    let url = try XCTUnwrap(URL(string: link))
    return DeepLink.Executable(
      link: try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: true)),
      plainUrl: url,
      action: .rqes
    )
  }
}
