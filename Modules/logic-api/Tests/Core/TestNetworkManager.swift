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
import os
@testable import logic_api
@testable import logic_test

final class TestNetworkManager: EudiTest {

  private var networkManager: NetworkManagerImpl!

  override func setUp() {
    super.setUp()
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [RecordingURLProtocol.self]
    networkManager = NetworkManagerImpl(
      with: StubNetworkSessionProvider(urlSession: URLSession(configuration: configuration))
    )
  }

  override func tearDown() {
    RecordingURLProtocol.reset()
    networkManager = nil
    super.tearDown()
  }

  func testExecute_WhenTheRequestHasHeadersOfItsOwn_ThenSendsThemWithTheRequest() async throws {
    // Given
    RecordingURLProtocol.answer(with: #"{"value":"ok"}"#, statusCode: 200)
    let request = StubRequest(additionalHeaders: ["X-Api-Key": "key", "Content-Type": "application/jwt"])

    // When
    let response: StubResponse = try await networkManager.execute(
      with: request,
      parameters: [NetworkParameter(key: "lang", value: "en")]
    )

    // Then
    let sent = try XCTUnwrap(RecordingURLProtocol.sent)
    XCTAssertEqual(response.value, "ok")
    XCTAssertEqual(sent.url?.absoluteString, "https://provider.example/attestation?lang=en")
    XCTAssertEqual(sent.httpMethod, "POST")
    XCTAssertEqual(sent.value(forHTTPHeaderField: "X-Api-Key"), "key")
    XCTAssertEqual(sent.value(forHTTPHeaderField: "Content-Type"), "application/jwt")
  }

  func testExecute_WhenTheRequestHasNoHeadersOfItsOwn_ThenSendsJson() async throws {
    // Given
    RecordingURLProtocol.answer(with: #"{"value":"ok"}"#, statusCode: 200)

    // When
    let _: StubResponse = try await networkManager.execute(with: StubRequest(additionalHeaders: [:]), parameters: nil)

    // Then
    XCTAssertEqual(RecordingURLProtocol.sent?.value(forHTTPHeaderField: "Content-Type"), "application/json")
  }

  func testExecute_WhenTheServerRefuses_ThenThrowsItsStatusCode() async {
    // Given
    RecordingURLProtocol.answer(with: "", statusCode: 403)

    // When
    do {
      let _: StubResponse = try await networkManager.execute(with: StubRequest(additionalHeaders: [:]), parameters: nil)

      // Then
      XCTFail("Expected execute to throw")
    } catch NetworkError.httpStatus(let code, _) {
      XCTAssertEqual(code, 403)
    } catch {
      XCTFail("Unexpected error: \(error)")
    }
  }

  func testExecute_WhenTheAnswerCannotBeRead_ThenThrowsADecodingError() async {
    // Given
    RecordingURLProtocol.answer(with: "no json", statusCode: 200)

    // When
    do {
      let _: StubResponse = try await networkManager.execute(with: StubRequest(additionalHeaders: [:]), parameters: nil)

      // Then
      XCTFail("Expected execute to throw")
    } catch NetworkError.decoding {
    } catch {
      XCTFail("Unexpected error: \(error)")
    }
  }

  func testExecute_WhenTheHostIsNoAddress_ThenThrowsAndSendsNothing() async {
    // Given
    let request = StubRequest(additionalHeaders: [:], host: "%")

    // When
    do {
      let _: StubResponse = try await networkManager.execute(with: request, parameters: nil)

      // Then
      XCTFail("Expected execute to throw")
    } catch NetworkError.invalidUrl {
      XCTAssertNil(RecordingURLProtocol.sent)
    } catch {
      XCTFail("Unexpected error: \(error)")
    }
  }
}

private extension TestNetworkManager {

  struct StubRequest: NetworkRequest {
    typealias Response = StubResponse

    let additionalHeaders: [String: String]
    var host = "https://provider.example"
    var method: NetworkMethod { .POST }
    var path: String { "attestation" }
  }

  struct StubResponse: Decodable, Sendable {
    let value: String
  }

  struct StubNetworkSessionProvider: NetworkSessionProvider {
    let urlSession: URLSession
  }

  /// Answers every request of a session it is installed in with the answer set last, and records the request.
  final class RecordingURLProtocol: URLProtocol {

    private struct State: Sendable {
      var body = Data()
      var statusCode = 200
      var sent: URLRequest?
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    static var sent: URLRequest? {
      state.withLock { $0.sent }
    }

    static func reset() {
      state.withLock { $0 = State() }
    }

    static func answer(with body: String, statusCode: Int) {
      state.withLock { state in
        state.body = Data(body.utf8)
        state.statusCode = statusCode
      }
    }

    override static func canInit(with request: URLRequest) -> Bool {
      true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
      request
    }

    override func startLoading() {
      let request = request
      let state = Self.state.withLock { state in
        state.sent = request
        return state
      }
      guard
        let address = request.url,
        let response = HTTPURLResponse(
          url: address,
          statusCode: state.statusCode,
          httpVersion: nil,
          headerFields: ["Content-Type": "application/json"]
        )
      else {
        client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
        return
      }
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: state.body)
      client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
  }
}
