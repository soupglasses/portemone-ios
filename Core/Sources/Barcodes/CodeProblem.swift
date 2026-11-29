// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// Why a format cannot draw a value, and what would make it work.
public struct CodeProblem: Equatable, Sendable {
  public let value: String
  public let format: BarcodeFormat
  public let error: BarcodeError
  /// The first character the format lacks.
  public let character: Character?
  /// The same value written the way the format takes it.
  public let correction: String?
  /// Formats that can draw the value as it is, the most similar ones first.
  public let alternatives: [BarcodeFormat]

  /// Nil when the format can draw the value.
  public init?(_ value: String, as format: BarcodeFormat) {
    do {
      try format.validate(value)
      return nil
    } catch let error as BarcodeError {
      self.error = error
    } catch {
      self.error = .unsupported
    }
    self.value = value
    self.format = format
    character =
      self.error == .unsupportedCharacters
      ? value.first { (try? format.validate(String($0))) == nil } : nil
    correction = Self.corrections(of: value).first { (try? format.validate($0)) != nil }
    alternatives = Self.candidates(for: self.error, in: format).filter {
      (try? $0.validate(value)) != nil
    }
  }

  public var hasOnlyDigits: Bool { value.allSatisfy { $0.isASCII && $0.isNumber } }

  /// How many digits the format takes, when the value has only digits and too few of them.
  public var missingDigits: Int? {
    guard case .needsDigits(let count) = error, value.count < count, hasOnlyDigits else {
      return nil
    }
    return count
  }

  private static func candidates(
    for error: BarcodeError, in format: BarcodeFormat
  ) -> [BarcodeFormat] {
    switch error {
    // A typing mistake, which another format would only hide.
    case .empty, .invalidCheckDigit: []
    case .needsDigits:
      similar(to: format).filter { [.ean13, .upcA, .ean8, .upcE, .itf14].contains($0) }
    default: similar(to: format)
    }
  }

  /// Only ways of writing the same number: separators that cards print between groups, and case.
  private static func corrections(of value: String) -> [String] {
    let joined = value.filter { !$0.isWhitespace && $0 != "-" }
    let trimmed = value.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace)
    return [String(trimmed.reversed()), joined, value.uppercased(), joined.uppercased()]
      .filter { $0 != value && !$0.isEmpty }
  }

  private static func similar(to format: BarcodeFormat) -> [BarcodeFormat] {
    let linear: [BarcodeFormat] = [.ean13, .upcA, .ean8, .upcE, .itf14, .code128, .code93, .itf]
    let matrix: [BarcodeFormat] = [.qrCode, .aztec, .pdf417, .dataMatrix]
    let isMatrix = matrix.contains(format)
    return (isMatrix ? matrix + linear : linear + matrix).filter { $0 != format }
  }
}
