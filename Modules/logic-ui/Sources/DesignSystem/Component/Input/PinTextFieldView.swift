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
import SwiftUI
import logic_resources

public struct PinTextFieldView: View {

  // MARK: - Properties
  private let pinTitle: LocalizableStringKey?
  /// What the user types here, for VoiceOver.
  private let accessibilityName: LocalizableStringKey
  private let maxDigits: Int
  private let isSecureEntry: Bool
  private let shouldUseFullScreen: Bool
  private let hasError: Bool
  private let isDisabled: Bool

  @State private var stateForDigit: [FieldState]
  @State private var currentIndex: Int = 0
  @State private var isInEditMode = false
  @State private var toggleLine = false

  // MARK: - Observables
  @Binding private var numericText: String
  @Binding private var canFocus: Bool

  @FocusState private var focused: Bool

  let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

  private var activeIndex: Int {
    return currentIndex - 1
  }

  private var computeDotsSize: (width: CGFloat, height: CGFloat) {
    guard shouldUseFullScreen else {
      return (
        width: 45.0 / UIScreen.main.zoomFactor,
        height: 55.0 / UIScreen.main.zoomFactor
      )
    }
    let size = (getScreenRect().width - CGFloat((maxDigits + 1) * 10)) / CGFloat(maxDigits)
    return (width: size, height: (size + 10))
  }

  public init(
    pinTitle: LocalizableStringKey? = nil,
    accessibilityName: LocalizableStringKey,
    numericText: Binding<String>,
    maxDigits: Int,
    isSecureEntry: Bool,
    canFocus: Binding<Bool> = .constant(true),
    shouldUseFullScreen: Bool = false,
    hasError: Bool = false,
    isDisabled: Bool = false
  ) {
    self.pinTitle = pinTitle
    self.accessibilityName = accessibilityName
    self._numericText = numericText
    self._canFocus = canFocus
    self.maxDigits = maxDigits
    self.isSecureEntry = isSecureEntry
    self.shouldUseFullScreen = shouldUseFullScreen
    self.hasError = hasError
    self.isDisabled = isDisabled

    self.stateForDigit = Array(repeating: FieldState.inactive, count: maxDigits)
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: SPACING_SMALL) {
      if let pinTitle {
        Text(pinTitle)
          .typography(Theme.shared.font.bodyLarge)
          .foregroundColor(Theme.shared.color.primaryLabel)
      }

      ZStack {
        pinDots
        backgroundField
      }
    }
  }

  private var pinDots: some View {
    HStack(spacing: shouldUseFullScreen ? 0.0 : 10) {
      ForEach(0..<maxDigits, id: \.self) { index in
        createMainComponent(input: getEachDigit(at: index), index: index)
          .frame(width: computeDotsSize.width, height: computeDotsSize.height, alignment: .center)
          .background(
            RoundedRectangle(cornerRadius: 5.0)
              .stroke(
                hasError ?
                Theme.shared.color.red :
                  stateForDigit[index].color
              )
          )
          .accessibilityLocator(Locators.pinTextField, with: "_\(index)", label: accessibilityName(ofDigitAt: index))
          .accessibilityValue(Text(accessibilityText(for: getEachDigit(at: index))))
        if shouldUseFullScreen && index < (maxDigits - 1) {
          Spacer()
        }
      }
      if !shouldUseFullScreen {
        Spacer()
      }
    }
  }

  @ViewBuilder
  private func createMainComponent(input: String, index: Int) -> some View {

    let size = computeDotsSize.width / 4
    let canShowLine = index == currentIndex && focused

    if input.isEmpty && canShowLine {
      showLine()
    } else if isSecureEntry {
      let image: Image = input.isEmpty
      ? Image(systemName: "")
      : Theme.shared.image.circle
      image
        .resizable()
        .frame(width: size, height: size, alignment: .center)
        .foregroundColor(
          hasError
          ? Theme.shared.color.red
          : Theme.shared.color.primaryLabel
        )
    } else {
      Text(input)
        .typography(Theme.shared.font.bodyLarge)
    }
  }

  @ViewBuilder
  private func showLine() -> some View {

    let height = computeDotsSize.height / 3

    HStack {
      Divider()
        .frame(width: 1, height: height)
        .background(Theme.shared.color.primaryLabel)
    }
    .opacity(toggleLine ? 1 : 0)
    .onReceive(timer) { _ in
      toggleLine.toggle()
    }
  }

  private var backgroundField: some View {
    return TextField(
      "",
      text: $numericText,
      onEditingChanged: { isEditing in
        self.isInEditMode = isEditing
        if isEditing, self.stateForDigit[safe: numericText.count] != nil {
          self.stateForDigit[numericText.count] = .active
        }
      },
      onCommit: {
        submitPin()
        stateForDigit = Array(repeating: FieldState.inactive, count: maxDigits)
      }
    )
    .onChange(of: numericText) { _, newValue in
      self.numericText = newValue
      self.currentIndex = newValue.count > maxDigits ? maxDigits : newValue.count
      self.submitPin()

      for index in (0..<maxDigits) {
        self.stateForDigit[index] = numericText.count == index  ? .active : .inactive
      }
    }
    .accentColor(.clear)
    .foregroundColor(.clear)
    .keyboardType(.numberPad)
    .textContentType(.oneTimeCode)
    .accessibilityLabel(Text(accessibilityName))
    .accessibilityValue(Text(accessibilityText(for: numericText)))
    .frame(width: self.isInEditMode ? 0 : nil, height: nil)
    .focused($focused)
    .disabled(isDisabled)
    .onChange(of: isDisabled) { _, newValue in
      if newValue {
        self.focused = false
      }
    }
    .if(canFocus && !isDisabled) { view in
      view
        .onAppearDelayed {
          self.focused = true
        }
    }
  }

  private func submitPin() {

    guard !numericText.isEmpty else {
      return
    }

    if numericText.count > maxDigits {
      numericText = String(numericText.prefix(maxDigits))
      submitPin()
    }
  }

  private func getEachDigit(at index: Int) -> String {
    guard index < numericText.digits.count else { return "" }
    return self.numericText.digits[index].numberString
  }
}

private extension String {

  var digits: [Int] {
    var result = [Int]()
    for char in self {
      if let number = Int(String(char)) {
        result.append(number)
      }
    }
    return result
  }
}

private extension Int {

  var numberString: String {
    guard self < 10 else { return "0" }
    return String(self)
  }
}

extension PinTextFieldView {

  /// The spoken name of the box of one digit. The first box says what to type too, because the field itself has no size
  /// while the user types, and VoiceOver skips it.
  func accessibilityName(ofDigitAt index: Int) -> String {
    let digit = LocalizableStringKey.pinDigitDescription([(index + 1).string, maxDigits.string]).toString
    return index == 0 ? "\(accessibilityName.toString), \(digit)" : digit
  }

  /// What VoiceOver reads for the typed text: a secure entry is never read aloud, only a bullet for each digit.
  func accessibilityText(for input: String) -> String {
    isSecureEntry ? String(repeating: "\u{2022}", count: input.count) : input
  }
}

extension PinTextFieldView {
  enum FieldState {
    case inactive
    case active

    var color: Color {
      return switch self {
      case .inactive:
        Theme.shared.color.separator
      case .active:
        Theme.shared.color.accent
      }
    }
  }
}

struct PinTextFieldViewPreview: View {
  @State private var numerText = ""

  var body: some View {
    VStack(alignment: .center) {
      PinTextFieldView(
        accessibilityName: .enterYourPin,
        numericText: $numerText,
        maxDigits: 6,
        isSecureEntry: false
      )

      PinTextFieldView(
        accessibilityName: .enterYourPin,
        numericText: $numerText,
        maxDigits: 6,
        isSecureEntry: true
      )

      PinTextFieldView(
        accessibilityName: .enterYourPin,
        numericText: $numerText,
        maxDigits: 6,
        isSecureEntry: false,
        hasError: true
      )
    }
    .padding()
  }
}

#Preview {
  Group {
    PinTextFieldViewPreview().lightModePreview()
    PinTextFieldViewPreview().darkModePreview()
  }
}
