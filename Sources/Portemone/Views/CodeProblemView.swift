// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes
import SwiftUI

/// Why a code cannot be drawn, with the ways to fix it.
struct CodeProblemView: View {
  let problem: CodeProblem
  @Binding var value: String
  @Binding var format: BarcodeFormat

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      FieldProblem(problem.message)
      if problem.correction != nil || !problem.alternatives.isEmpty {
        VStack(alignment: .leading, spacing: 8) {
          if let correction = problem.correction {
            Button {
              value = correction
            } label: {
              Text("Change to \(correction)").lineLimit(1).truncationMode(.middle)
            }
            .accessibilityIdentifier("correctCode")
          }
          ForEach(problem.alternatives.prefix(2), id: \.self) { other in
            Button("Use \(String(localized: other.title)) instead") { format = other }
          }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        Text("Pick the one that matches your card, then compare the two codes.")
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
    }
    .padding(.vertical, 4)
  }
}

/// What is wrong with the field above, and how to fix it.
struct FieldProblem: View {
  private let message: LocalizedStringResource

  init(_ message: LocalizedStringResource) { self.message = message }

  var body: some View {
    Label {
      Text(message)
    } icon: {
      Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
    }
    .font(.subheadline)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("fieldProblem")
  }
}

extension CodeProblem {
  var message: LocalizedStringResource {
    let name = String(localized: format.title)
    switch error {
    case .empty:
      return "Enter the number printed at the code on your card, or choose No code as its format."
    case .needsDigits(let count):
      if !hasOnlyDigits {
        return
          "\(name) has only digits, \(count) of them. Remove the other characters, or choose another code format."
      }
      return
        "\(name) has \(count) digits, and this has \(value.count). Check the number, or choose another code format."
    case .invalidCheckDigit:
      return
        "One of these digits is wrong, because the last one does not match the rest. Compare them with your card."
    case .invalidNumberSystem:
      return "\(name) starts with 0 or 1. Compare the number with your card."
    case .needsEvenDigits:
      if !hasOnlyDigits {
        return
          "\(name) has only digits. Remove the other characters, or choose another code format."
      }
      return
        "\(name) has an even number of digits, and this has \(value.count). Check for a missing digit, such as a zero at the start."
    case .invalidCodabar:
      return
        "\(name) starts and ends with a letter from A to D, with digits between, such as A1234B. Add the letters, or choose another code format."
    case .unsupportedCharacters:
      guard let character else {
        return "\(name) cannot hold some of these characters. Choose another code format."
      }
      if character.isLowercase, character.isASCII {
        return
          "\(name) has only capital letters, so it cannot hold \u{201C}\(String(character))\u{201D}. Use capitals, or choose another code format."
      }
      return
        "\(name) cannot hold \u{201C}\(String(character))\u{201D}. Remove it, or choose another code format."
    case .tooLong:
      return "This is too long for \(name). Shorten it, or choose a code format that holds more."
    case .unsupported:
      return "Choose a code format for this value."
    }
  }
}
