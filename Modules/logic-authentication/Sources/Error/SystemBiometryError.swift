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

import Foundation
import logic_resources

public enum SystemBiometryError: Error, LocalizedError, Identifiable, Sendable {
  case deniedAccess
  case noFaceIdEnrolled
  case noFingerprintEnrolled
  case biometricError
  case biometryNotSupported
  case biometryLockedOut
  /// The user, the system or the app ended the prompt, which is not shown as an error.
  case cancelled

  public var id: String { localizedDescription }

  public var errorDescription: String? {
    return switch self {
    case .deniedAccess:
      LocalizableStringKey.biometryDeniedAccessError.toString
    case .noFaceIdEnrolled:
      LocalizableStringKey.biometryNoFaceIdEnrolledError.toString
    case .noFingerprintEnrolled:
      LocalizableStringKey.biometryNoFingerprintEnrolledError.toString
    case .biometricError:
      LocalizableStringKey.biometryNotRecognizedError.toString
    case .biometryNotSupported:
      LocalizableStringKey.biometryNotSupportedError.toString
    case .biometryLockedOut:
      LocalizableStringKey.biometryLockedOutError.toString
    case .cancelled:
      nil
    }
  }
}
