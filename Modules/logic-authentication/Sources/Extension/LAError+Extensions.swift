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
import LocalAuthentication

extension LAError {
  /// The error the wallet shows for a prompt that failed. A prompt the user, the system or the app ended, or that could
  /// not be shown, is a cancellation.
  func toSystemBiometryError(biometryType: LABiometryType) -> SystemBiometryError {
    switch code {
    case .userCancel, .systemCancel, .appCancel, .userFallback, .notInteractive:
      .cancelled
    case .biometryLockout:
      .biometryLockedOut
    case .biometryNotAvailable:
      .deniedAccess
    case .biometryNotEnrolled:
      biometryType == .faceID ? .noFaceIdEnrolled : .noFingerprintEnrolled
    default:
      .biometricError
    }
  }
}
