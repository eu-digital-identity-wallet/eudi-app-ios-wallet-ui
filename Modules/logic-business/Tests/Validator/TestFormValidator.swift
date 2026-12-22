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
@testable import logic_business
@testable import logic_test

final class TestFormValidator: EudiTest {
  
  private let plainErrorMessage = "generic_error_description"
  
  private var formValidator : FormValidator!
  
  private var validationError : FormValidationResult!
  private var validationSuccess : FormValidationResult!
  
  override func setUp() {
    formValidator = FormValidatorImpl()
    validationError = FormValidationResult(isValid: false, message: plainErrorMessage)
    validationSuccess = FormValidationResult(isValid: true)
  }
  
  func testValidateUrl_WhenValuesAreCheckedAsUrls_ThenOnlyUrlsWithASchemeHostAndQuerySucceed() async {
    // Given
    let rules = [Rule.ValidateUrl(errorMessage: plainErrorMessage, shouldValidatePath: false)]
    
    // Then
    await validateForm(
      rules,
      "",
      validationError
    )
    await validateForm(
      rules,
      "invalid_url",
      validationError
    )
    await validateForm(
      rules,
      "123456789",
      validationError
    )
    await validateForm(
      rules,
      "http://example.com",
      validationError
    )
    await validateForm(
      rules,
      "https://notarealproject.com/otherpath",
      validationError
    )
    await validateForm(
      rules,
      "https://notarealproject.com/bad_query_param?",
      validationError
    )
    await validateForm(
      rules,
      "ftp://projectsite.com",
      validationError
    )
    await validateForm(
      rules,
      "mocked-scheme://mocked-host?mocked-query-param=some-value",
      validationSuccess
    )
    await validateForm(
      rules,
      "mocked.scheme://mocked.host?mocked.query.param=some.value",
      validationSuccess
    )
    await validateForm(
      rules,
      "eudi-openid4vp%3A%2F%2Fdev.verifier-backend.eudiw.dev%3Fclient_id%3Ddev.verifier-backend.eudiw.dev%26request_uri%3Dhttps%3A%2F%2Fdev.verifier-backend.eudiw.dev%2Fwallet%2Frequest.jwt%2F1234",
      validationSuccess
    )
    await validateForm(
      rules,
      "openid-credential-offer://credential_offer?credential_offer=%7B%22credential_issuer%22:%20%22https://dev.issuer.eudiw.dev%22%2C%20%22credential_configuration_ids%22:%20%5B%22eu.europa.ec.eudi.pid_mdoc%22%5D%2C%20%22grants%22:%20%7B%22urn:ietf:params:oauth:grant-type:pre-authorized_code%22:%20%7B%22pre-authorized_code%22:%20%22some_code%22%2C%20%22tx_code%22:%20%7B%22length%22:%205%2C%20%22input_mode%22:%20%22numeric%22%2C%20%22description%22:%20%22Please%20provide%20the%20one-time%20code.%22%7D%7D%7D%7D",
      validationSuccess
    )
    await validateForm(
      rules,
      "eudi-openid4vp://dev.verifier-backend.eudiw.dev?client_id=dev.verifier-backend.eudiw.dev&request_uri=https://dev.verifier-backend.eudiw.dev/wallet/request.jwt/1234",
      validationSuccess
    )
    await validateForm(
      rules,
      "openid-credential-offer://credential_offer?credential_offer={\"credential_issuer\": \"https://dev.issuer.eudiw.dev\", \"credential_configuration_ids\": [\"eu.europa.ec.eudi.pid_mdoc\"], \"grants\": {\"urn:ietf:params:oauth:grant-type:pre-authorized_code\": {\"pre-authorized_code\": \"some_code\", \"tx_code\": {\"length\": 5, \"input_mode\": \"numeric\", \"description\": \"Please provide the one-time code.\"}}}}",
      validationSuccess
    )
    await validateForm(
      [Rule.ValidateUrl(errorMessage: plainErrorMessage, shouldValidateHost: true, shouldValidatePath: false)],
      "openid-credential-offer://?credential_offer=%7B%22credential_issuer%22:%20%22https://dev.issuer.eudiw.dev%22%2C%20%22credential_configuration_ids%22:%20%5B%22eu.europa.ec.eudi.pid_mdoc%22%5D%2C%20%22grants%22:%20%7B%22urn:ietf:params:oauth:grant-type:pre-authorized_code%22:%20%7B%22pre-authorized_code%22:%20%22some_code%22%2C%20%22tx_code%22:%20%7B%22length%22:%205%2C%20%22input_mode%22:%20%22numeric%22%2C%20%22description%22:%20%22Please%20provide%20the%20one-time%20code.%22%7D%7D%7D%7D",
      validationError
    )
    await validateForm(
      [Rule.ValidateUrl(errorMessage: plainErrorMessage, shouldValidatePath: true)],
      "openid-credential-offer://credential_offer/path1/path2?credential_offer=%7B%22credential_issuer%22:%20%22https://dev.issuer.eudiw.dev%22%2C%20%22credential_configuration_ids%22:%20%5B%22eu.europa.ec.eudi.pid_mdoc%22%5D%2C%20%22grants%22:%20%7B%22urn:ietf:params:oauth:grant-type:pre-authorized_code%22:%20%7B%22pre-authorized_code%22:%20%22some_code%22%2C%20%22tx_code%22:%20%7B%22length%22:%205%2C%20%22input_mode%22:%20%22numeric%22%2C%20%22description%22:%20%22Please%20provide%20the%20one-time%20code.%22%7D%7D%7D%7D",
      validationSuccess
    )
  }

  /// An address without a path, such as `https://example.com`, fails when a path is asked for.
  func testValidateUrl_WhenPathIsEmptyAndShouldValidatePath_ThenFailsValidation() async {
    // Given
    let rules = [Rule.ValidateUrl(
      errorMessage: plainErrorMessage,
      shouldValidateHost: false,
      shouldValidateSchema: false,
      shouldValidateQuery: false,
      shouldValidatePath: true
    )]

    // Then
    await validateForm(rules, "https://example.com", validationError)
  }

  private func validateForm(
    _ rules: [Rule],
    _ value: String,
    _ validationResult: FormValidationResult
  ) async {
    let result = await formValidator.validateForm(form: ValidatableForm(inputs: [rules : value]))
    XCTAssertEqual(validationResult, result)
  }
}

