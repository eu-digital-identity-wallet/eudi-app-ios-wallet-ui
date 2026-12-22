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

public protocol FormValidator: Sendable {
  func validateForm(form: ValidatableForm) async -> FormValidationResult
}

final actor FormValidatorImpl: FormValidator {

  public func validateForm(form: ValidatableForm) async -> FormValidationResult {
    var foundError = false
    for input in form.inputs {
      let rules = input.key
      let value = input.value
      for rule in rules {
        if let result = self.validateRule(rule: rule, value: value) {
          foundError = true
          return result
        }
      }
    }
    if !foundError {
      return FormValidationResult(isValid: true)
    }
  }

  private func validateRule(rule: Rule, value: String) -> FormValidationResult? {

    switch rule {
    case .ValidateUrl(
      errorMessage: let errorMessage,
      shouldValidateHost: let shouldValidateHost,
      shouldValidateSchema: let shouldValidateSchema,
      shouldValidateQuery: let shouldValidateQuery,
      shouldValidatePath: let shouldValidatePath
    ):
      return checkValidationResult(
        isValid: isUrlValid(
          value: value,
          shouldValidateHost: shouldValidateHost,
          shouldValidateSchema: shouldValidateSchema,
          shouldValidateQuery: shouldValidateQuery,
          shouldValidatePath: shouldValidatePath
        ),
        errorMessage: errorMessage
      )
    }
  }

  private func isUrlValid(
    value: String,
    shouldValidateHost: Bool,
    shouldValidateSchema: Bool,
    shouldValidateQuery: Bool,
    shouldValidatePath: Bool
  ) -> Bool {

    guard
      !value.isEmpty,
      let url = value.toCompatibleUrl(),
      let components = URLComponents(url: url, resolvingAgainstBaseURL: true)
    else {
      return false
    }

    if shouldValidateHost && components.host.isNilOrEmpty() {
      return false
    }

    if shouldValidateSchema && components.scheme.isNilOrEmpty() {
      return false
    }

    if shouldValidateQuery && components.query.isNilOrEmpty() {
      return false
    }

    if shouldValidatePath && components.path.isEmpty == true {
      return false
    }

    return true
  }

  private func checkValidationResult(isValid: Bool, errorMessage: String) -> FormValidationResult? {
    if !isValid {
      return FormValidationResult(isValid: isValid, message: errorMessage)
    }
    return nil
  }
}

public struct ValidatableForm: Equatable, Sendable {
  let inputs: [[Rule]: String]

  public init(inputs: [[Rule]: String]) {
    self.inputs = inputs
  }
}

public struct FormValidationResult: Equatable, Sendable {
  public let isValid: Bool
  public let message: String

  public init(isValid: Bool, message: String = "") {
    self.isValid = isValid
    self.message = message
  }
}

public protocol FormValidatorInteractor: Sendable {
  func validateForm(form: ValidatableForm) async -> FormValidationResult
}

public enum Rule: Hashable, Sendable {
  case ValidateUrl(
    errorMessage: String,
    shouldValidateHost: Bool = true,
    shouldValidateSchema: Bool = true,
    shouldValidateQuery: Bool = true,
    shouldValidatePath: Bool = true
  )
}
