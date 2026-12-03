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
import feature_common
import logic_core

final class ProximityLoadingViewModel<Router: RouterHost, RequestItem: Sendable>: BaseLoadingViewModel<Router, RequestItem> {

  private let interactor: ProximityInteractor
  private var publisherTask: Task<Void, Error>?
  private var coordinator: ProximitySessionCoordinator?
  private var isSendingResponse = false
  private var isClosingFailedSend = false

  init(
    router: Router,
    interactor: ProximityInteractor,
    relyingParty: String,
    relyingPartyIsTrusted: Bool,
    originator: AppRoute,
    requestItems: [ListItemSection<RequestItem>]
  ) {

    self.interactor = interactor
    super.init(
      router: router,
      originator: originator,
      requestItems: requestItems,
      relyingParty: relyingParty,
      relyingPartyIsTrusted: relyingPartyIsTrusted,
      cancellationTimeout: 5
    )
  }

  override func getTitle() -> LocalizableStringKey {
    .requestDataTitle([getRelyingParty()])
  }

  override func getCaption() -> LocalizableStringKey {
    .requestsTheFollowing
  }

  private func getOnSuccessRoute() -> AppRoute {
    publisherTask?.cancel()
    return .featureProximityModule(
      .proximitySuccess(
        config: DocumentSuccessUIConfig(
          successNavigation: .pop(screen: getOriginator()),
          relyingParty: getRelyingParty(),
          relyingPartyIsTrusted: isRelyingPartyIstrusted(),
          isIssuingDocument: false
        ),
        getRequestItems()
      )
    )
  }

  override func getOnPopRoute() -> AppRoute? {
    publisherTask?.cancel()
    guard let coordinator = self.coordinator else { return nil }
    return .featureProximityModule(
      .proximityRequest(
        presentationCoordinator: coordinator,
        originator: getOriginator()
      )
    )
  }

  /// WalletKit can publish the send error before returning it to the caller.
  override func doWork() async {
    guard !isSendingResponse else { return }
    isSendingResponse = true
    defer { isSendingResponse = false }

    startPublisherTask()
    await getCoordinator()

    let state = await interactor.onSendResponse()

    switch state {
    case .sent: break
    case .sendFailed(let error):
      publisherTask?.cancel()
      setState {
        $0.copy(
          error: .init(
            description: .custom(error.errorMessage),
            cancelAction: self.closeFailedSend()
          )
        )
      }
    case .failure(let error):
      self.onError(with: error)
    }
  }

  /// Stops the failed session before returning to the route that started proximity.
  private func closeFailedSend() {
    guard !isClosingFailedSend else { return }
    isClosingFailedSend = true
    Task { [weak self, interactor] in
      await interactor.stopPresentation()
      guard
        let self,
        case .featureProximityModule(.proximityLoader(_, _, let activeCoordinator, _, _)) = router.getCurrentScreen(),
        activeCoordinator === coordinator
      else { return }
      onNavigate(type: .popTo(getOriginator()))
    }
  }

  private func startPublisherTask() {
    if publisherTask == nil || publisherTask?.isCancelled == true {
      publisherTask = Task {
        await self.subscribeToCoordinatorPublisher()
      }
      Task { try? await self.publisherTask?.value }
    }
  }

  private func subscribeToCoordinatorPublisher() async {
    switch await self.interactor.getSessionStatePublisher() {
    case .success(let publisher):
      for try await state in publisher {
        guard !Task.isCancelled else { return }
        switch state {
        case .error(let error):
          if !isSendingResponse {
            self.onError(with: error)
          }
        case .responseSent:
          Task { [interactor] in await interactor.stopPresentationOnceTheReaderLeaves() }
          self.onNavigate(
            type: .push(
              getOnSuccessRoute()
            )
          )
        default:
          ()
        }
      }
    case .failure(let error):
      self.onError(with: error)
    }
  }

  private func getCoordinator() async {
    switch await interactor.getCoordinator() {
    case .success(let proximitySessionCoordinator):
      self.coordinator = proximitySessionCoordinator
    case .failure:
      self.coordinator = nil
    }
  }
}
