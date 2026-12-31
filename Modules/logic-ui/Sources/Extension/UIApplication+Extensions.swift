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
import UIKit
import os

public extension UIApplication {
  var currentUIWindow: UIWindow? {
    return self
      .connectedScenes
      .flatMap { ($0 as? UIWindowScene)?.windows ?? [] }
      .first { $0.isKeyWindow }
  }
  /// True while the RQES SDK's screens are presented over the wallet's own, for the session lock
  /// (`SessionController.setCovered(_:)`) and for links that wait for the dashboard (`DeepLinkController`). The
  /// issuer's sign-in is marked by the issuance interactors instead, since it is not presented from the wallet's window.
  func isWalletCovered(byModules modules: [String], ignoringClosingScreens: Bool = false) -> Bool {
    Self.isCovered(
      presentedFrom: currentUIWindow?.rootViewController,
      byModules: modules,
      ignoringClosingScreens: ignoringClosingScreens
    )
  }

  /// True when a controller presented from `root`, at any depth, is a type of one of `modules`. With
  /// `ignoringClosingScreens` one that is just closing does not count, because the wallet's own screen is already
  /// coming back below it. The dashboard hands on a kept link at that moment.
  static func isCovered(
    presentedFrom root: UIViewController?,
    byModules modules: [String],
    ignoringClosingScreens: Bool = false
  ) -> Bool {
    var presented = root?.presentedViewController
    while let controller = presented {
      let typeName = String(reflecting: type(of: controller))
      if modules.contains(where: { typeName.hasPrefix($0 + ".") }) {
        return !(ignoringClosingScreens && controller.isBeingDismissed)
      }
      presented = controller.presentedViewController
    }
    return false
  }

  /// True while a screen presented over the wallet's own, such as a sheet or the RQES SDK's screens, is closing.
  var isPresentedScreenClosing: Bool {
    Self.isClosing(presentedFrom: currentUIWindow?.rootViewController)
  }

  /// True when a controller presented from `root`, at any depth, is closing.
  static func isClosing(presentedFrom root: UIViewController?) -> Bool {
    var presented = root?.presentedViewController
    while let controller = presented {
      if controller.isBeingDismissed {
        return true
      }
      presented = controller.presentedViewController
    }
    return false
  }

  func hideKeyboard() {
    self.sendAction(
      #selector(UIResponder.resignFirstResponder),
      to: nil,
      from: nil,
      for: nil
    )
  }
  func openAppSettings() {
    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
    self.open(url, options: [:])
  }

  /// Runs `operation` while iOS lets the app go on in the background, so that a step started before the user leaves
  /// the app is not suspended halfway. The time is iOS's to give; when it runs out the task is ended and `operation`
  /// goes on only while the app is still running.
  func keepRunningInBackground<T>(named name: String, while operation: () async -> T) async -> T {
    let identifier = OSAllocatedUnfairLock(initialState: UIBackgroundTaskIdentifier.invalid)
    let end: @MainActor @Sendable () -> Void = {
      let current = identifier.withLock { stored in
        let value = stored
        stored = .invalid
        return value
      }
      if current != .invalid {
        UIApplication.shared.endBackgroundTask(current)
      }
    }
    let started = beginBackgroundTask(withName: name, expirationHandler: end)
    identifier.withLock { $0 = started }
    let value = await operation()
    end()
    return value
  }
}
