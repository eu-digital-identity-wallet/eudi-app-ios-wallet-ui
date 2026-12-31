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
import UIKit
@testable import logic_ui
@testable import logic_test

final class TestUIApplicationExtensions: EudiTest {

  @MainActor
  func testIsCovered_WhenAControllerOfACoveringModuleIsPresented_ThenIsTrue() {
    // Given
    let root = StubPresentingController(presenting: StubPresentingController(presenting: nil))

    // When
    let result = UIApplication.isCovered(presentedFrom: root, byModules: ["logic_ui_tests"])

    // Then
    XCTAssertTrue(result)
  }

  @MainActor
  func testIsCovered_WhenTheCoveringControllerIsPresentedOverAnother_ThenIsTrue() {
    // Given
    let covering = CoveringScreens.StubController(presenting: nil)
    let root = StubPresentingController(presenting: StubPresentingController(presenting: covering))

    // When
    let result = UIApplication.isCovered(presentedFrom: root, byModules: ["logic_ui_tests.CoveringScreens"])

    // Then
    XCTAssertTrue(result)

    // When
    let result2 = UIApplication.isCovered(presentedFrom: root, byModules: ["logic_ui_tests.OtherScreens"])

    // Then
    XCTAssertFalse(result2)
  }

  @MainActor
  func testIsCovered_WhenNothingIsPresentedOrOnlyOtherModules_ThenIsFalse() {
    // Given
    let root = StubPresentingController(presenting: UIViewController())

    // When
    let result = UIApplication.isCovered(presentedFrom: root, byModules: ["EudiRQESUi"])

    // Then
    XCTAssertFalse(result)

    // When
    let result2 = UIApplication.isCovered(presentedFrom: StubPresentingController(presenting: nil), byModules: ["EudiRQESUi"])

    // Then
    XCTAssertFalse(result2)

    // When
    let result3 = UIApplication.isCovered(presentedFrom: nil, byModules: ["EudiRQESUi"])

    // Then
    XCTAssertFalse(result3)
  }

  @MainActor
  func testIsCovered_WhenTheCoveringControllerIsClosing_ThenCountsUnlessClosingScreensAreIgnored() {
    // Given
    let covering = CoveringScreens.StubController(presenting: nil, isClosing: true)
    let root = StubPresentingController(presenting: covering)
    let modules = ["logic_ui_tests.CoveringScreens"]

    // When
    let result = UIApplication.isCovered(presentedFrom: root, byModules: modules)

    // Then
    XCTAssertTrue(result)

    // When
    let result2 = UIApplication.isCovered(presentedFrom: root, byModules: modules, ignoringClosingScreens: true)

    // Then
    XCTAssertFalse(result2)
  }

  @MainActor
  func testIsCovered_WhenClosingScreensAreIgnoredAndTheControllerStays_ThenIsTrue() {
    // Given
    let root = StubPresentingController(presenting: CoveringScreens.StubController(presenting: nil))

    // When
    let result = UIApplication.isCovered(
      presentedFrom: root,
      byModules: ["logic_ui_tests.CoveringScreens"],
      ignoringClosingScreens: true
    )

    // Then
    XCTAssertTrue(result)
  }

  @MainActor
  func testIsClosing_WhenAPresentedControllerIsClosing_ThenIsTrueAtAnyDepth() {
    // Given
    let closing = StubPresentingController(presenting: nil, isClosing: true)
    let staying = StubPresentingController(presenting: closing)

    // When
    let result = UIApplication.isClosing(presentedFrom: StubPresentingController(presenting: closing))

    // Then
    XCTAssertTrue(result)

    // When
    let result2 = UIApplication.isClosing(presentedFrom: StubPresentingController(presenting: staying))

    // Then
    XCTAssertTrue(result2)
  }

  @MainActor
  func testIsClosing_WhenThePresentedControllerStaysOrThereIsNone_ThenIsFalse() {
    // Given
    let staying = StubPresentingController(presenting: nil)

    // When
    let result = UIApplication.isClosing(presentedFrom: StubPresentingController(presenting: staying))

    // Then
    XCTAssertFalse(result)

    // When
    let result2 = UIApplication.isClosing(presentedFrom: staying)

    // Then
    XCTAssertFalse(result2)

    // When
    let result3 = UIApplication.isClosing(presentedFrom: nil)

    // Then
    XCTAssertFalse(result3)
  }

  @MainActor
  func testKeepRunningInBackground_WhenTheOperationEnds_ThenReturnsItsValue() async {
    // Given
    var ran = false

    // When
    let value = await UIApplication.shared.keepRunningInBackground(named: "test") { () async -> Int in
      ran = true
      return 42
    }

    // Then
    XCTAssertTrue(ran)
    XCTAssertEqual(value, 42)
  }
}

/// Stands for a covering SDK: its type names start with `logic_ui_tests.CoveringScreens.`.
enum CoveringScreens {
  final class StubController: StubPresentingController {}
}

class StubPresentingController: UIViewController {
  private let presented: UIViewController?
  private let isClosing: Bool

  init(presenting presented: UIViewController?, isClosing: Bool = false) {
    self.presented = presented
    self.isClosing = isClosing
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) {
    nil
  }

  override var presentedViewController: UIViewController? {
    presented
  }

  override var isBeingDismissed: Bool {
    isClosing
  }
}
