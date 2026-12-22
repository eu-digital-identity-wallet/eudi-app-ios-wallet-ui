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
import EudiRQESUi

public enum DocumentSignPartialState: Sendable {
  case success
  case failure(Error)
}

public protocol DocumentSignInteractor: Sendable {
  /// Hands the chosen file to the signing SDK. The access to the file stays open once the SDK has started, because the
  /// SDK reads the file later, also when the user returns from the signing service, and does not say when it is done.
  func initiateSigning(url: URL) async -> DocumentSignPartialState
}

final actor DocumentSignInteractorImpl: DocumentSignInteractor {

  private let configLogic: ConfigLogic

  init(configLogic: ConfigLogic) {
    self.configLogic = configLogic
  }

  func initiateSigning(url: URL) async -> DocumentSignPartialState {

    guard url.startAccessingSecurityScopedResource() else {
      return .failure(RuntimeError.genericError)
    }

    let eudiRQESUi: EudiRQESUi

    do {
      eudiRQESUi = try .instance()
    } catch {
      eudiRQESUi = await .init(config: configLogic.rqesConfig)
    }

    guard let controller = await UIApplication.shared.topViewController() else {
      url.stopAccessingSecurityScopedResource()
      return .failure(RuntimeError.genericError)
    }

    do {
      try await eudiRQESUi.initiate(
        on: controller,
        fileUrl: url
      )
      return .success
    } catch {
      url.stopAccessingSecurityScopedResource()
      return .failure(error)
    }
  }
}
