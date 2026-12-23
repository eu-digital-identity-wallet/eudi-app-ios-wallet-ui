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
import CodeScanner
import logic_resources
@testable import feature_common
@testable import feature_test
@testable import logic_test

final class TestScannerViewModel: EudiTest {

  @MainActor
  func testInitialize_WhenTheDeviceForbidsTheCamera_ThenSaysThatItIsNotAvailable() async {
    // Given
    let viewModel = makeViewModel(isCameraRestricted: true)

    // When
    await viewModel.initialize()

    // Then
    XCTAssertEqual(viewModel.viewState.error, .cameraUnavailableError)
    XCTAssertFalse(viewModel.viewState.canOpenSettings)
  }

  @MainActor
  func testInitialize_WhenTheDeviceAllowsTheCamera_ThenShowsNoError() async {
    // Given
    let viewModel = makeViewModel(isCameraRestricted: false)

    // When
    await viewModel.initialize()

    // Then
    XCTAssertNil(viewModel.viewState.error)
  }

  @MainActor
  func testOnError_WhenTheCameraIsRefused_ThenShowsThePermissionTextThatOpensTheSettings() {
    // Given
    let viewModel = makeViewModel()

    // When
    viewModel.onError(.permissionDenied)

    // Then
    XCTAssertEqual(viewModel.viewState.error, .cameraError)
    XCTAssertTrue(viewModel.viewState.canOpenSettings)
  }

  @MainActor
  func testOnError_WhenTheCameraFails_ThenSaysThatItIsNotAvailable() {
    let errors: [ScanError] = [.badInput, .badOutput, .initError(RuntimeError.genericError)]
    for error in errors {
      // Given
      let viewModel = makeViewModel()

      // When
      viewModel.onError(error)

      // Then
      XCTAssertEqual(viewModel.viewState.error, .cameraUnavailableError)
      XCTAssertFalse(viewModel.viewState.canOpenSettings)
    }
  }
}

private extension TestScannerViewModel {

  @MainActor
  func makeViewModel(isCameraRestricted: Bool = false) -> ScannerViewModel<MockRouterHost> {
    let interactor = MockScannerInteractor()
    stub(interactor) { mock in
      when(mock.isCameraRestricted()).thenReturn(isCameraRestricted)
    }
    return ScannerViewModel(
      config: ScannerUiConfig(flow: .presentation),
      router: MockRouterHost(),
      interactor: interactor
    )
  }
}
