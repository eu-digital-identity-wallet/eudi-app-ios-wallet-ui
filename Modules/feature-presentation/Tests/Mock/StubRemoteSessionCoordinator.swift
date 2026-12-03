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
import logic_business
@testable import logic_core

/// Lets a test suspend the coordinator's state read or send without a verifier connection.
final class StubRemoteSessionCoordinator: RemoteSessionCoordinator {

  let sendableCurrentValueSubject: SendableCurrentValueSubject<PresentationState>
  let relyingPartyRegistration: WrpRegistrationPolicy? = nil
  let relyingPartyWarningViolations: [String] = []
  let isRelyingPartyNotBoundToRequester = false
  let transactionIdentifier = "transaction"

  private let onReadState: (@Sendable () async -> PresentationState)?
  private let onSend: @Sendable (RequestItemConvertible) async throws -> Void

  convenience init(session: PresentationSession) {
    self.init(state: .loading, onSend: { _ in })
  }

  init(
    state: PresentationState,
    onReadState: (@Sendable () async -> PresentationState)? = nil,
    onSend: @escaping @Sendable (RequestItemConvertible) async throws -> Void
  ) {
    sendableCurrentValueSubject = .init(state)
    self.onReadState = onReadState
    self.onSend = onSend
  }

  func initialize() async {}

  func requestReceived() async throws -> PresentationRequest {
    throw PresentationSessionError.invalidState
  }

  func sendResponse(response: RequestItemConvertible) async throws {
    try await onSend(response)
  }

  func declineResponse() async throws {}

  func getState() async -> PresentationState {
    if let onReadState {
      return await onReadState()
    }
    return sendableCurrentValueSubject.getValue()
  }

  func getStream() -> AsyncStream<PresentationState> {
    sendableCurrentValueSubject.getAsyncStream()
  }

  func setState(presentationState: PresentationState) {
    sendableCurrentValueSubject.setValue(presentationState)
  }

  func stopPresentation() {
    sendableCurrentValueSubject.complete()
  }
}
