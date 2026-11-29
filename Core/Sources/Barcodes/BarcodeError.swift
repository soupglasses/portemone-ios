// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

public enum BarcodeError: Error, Equatable, Sendable {
  case empty
  /// The format takes exactly this many digits, its check digit included.
  case needsDigits(count: Int)
  case invalidCheckDigit
  /// A UPC-E value starts with 0 or 1.
  case invalidNumberSystem
  /// ITF takes an even number of digits.
  case needsEvenDigits
  /// Codabar takes digits or -$:/.+ between a start and a stop letter from A to D.
  case invalidCodabar
  case unsupportedCharacters
  case tooLong
  /// The format has no code to draw.
  case unsupported
}
