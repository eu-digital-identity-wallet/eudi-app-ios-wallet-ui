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

final class TestUrlSchemaController: EudiTest {

  func testRetrieveSchemas_WhenSeveralEntriesRegisterSchemes_ThenFindsThemInEach() {
    // Given
    let controller = makeController(urlTypes: [
      ["CFBundleURLSchemes": ["openid4vp", "rqes"]],
      ["CFBundleURLSchemes": ["mdoc-openid4vp"]]
    ])

    // When
    let schemas = controller.retrieveSchemas(with: "openid4vp")

    // Then
    XCTAssertEqual(schemas, ["openid4vp", "mdoc-openid4vp"])
  }

  func testRetrieveSchemas_WhenNoSchemeIsOfTheType_ThenReturnsNone() {
    // Given
    let controller = makeController(urlTypes: [["CFBundleURLSchemes": ["openid4vp"]]])

    // When
    let schemas = controller.retrieveSchemas(with: "rqes")

    // Then
    XCTAssertTrue(schemas.isEmpty)
  }

  func testRetrieveSchemas_WhenTheAppRegistersNothing_ThenReturnsNone() {
    // Given
    let controllers = [
      UrlSchemaControllerImpl(infoDictionary: nil),
      UrlSchemaControllerImpl(infoDictionary: [:]),
      makeController(urlTypes: [["CFBundleURLName": "wallet"]])
    ]

    // When
    let schemas = controllers.map { $0.retrieveSchemas(with: "openid4vp") }

    // Then
    XCTAssertEqual(schemas, [[], [], []])
  }
}

private extension TestUrlSchemaController {

  func makeController(urlTypes: [[String: Any]]) -> UrlSchemaControllerImpl {
    UrlSchemaControllerImpl(infoDictionary: ["CFBundleURLTypes": urlTypes])
  }
}
