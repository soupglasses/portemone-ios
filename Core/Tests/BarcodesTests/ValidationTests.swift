// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes
import Foundation
import Testing

private let numeric: [BarcodeFormat: String] = [
  .ean8: "96385074", .ean13: "5901234123457", .upcA: "012345678905", .upcE: "01234565",
  .itf14: "10012345000017",
]

@Test func `a card without a code takes any value and draws none`() throws {
  try BarcodeFormat.none.validate("anything")
  #expect(throws: BarcodeError.unsupported) { try BarcodeFormat.none.symbol(for: "anything") }
}

// Start, check and stop take 35 modules, and every other character 11.
@Test(arguments: [
  ("0000012345", 5), ("00123", 4), ("A0000001", 6), ("AB", 2), ("a\u{1}", 3), ("12", 1),
]) func `a Code 128 is as narrow as it can be`(value: String, characters: Int) throws {
  #expect(try BarcodeFormat.code128.symbol(for: value).width == characters * 11 + 35)
}

// The byte capacities of ISO/IEC 18004 at level M.
@Test(arguments: [
  (1, 21), (14, 21), (15, 25), (84, 37), (213, 57), (2331, 177),
]) func `a QR code is as small as it can be`(count: Int, size: Int) throws {
  #expect(try BarcodeFormat.qrCode.symbol(for: String(repeating: "x", count: count)).width == size)
}

@Test(arguments: numeric) func `numeric formats reject incomplete values`(
  format: BarcodeFormat, value: String
) {
  let wrongDigit = value.dropLast() + "\((value.last!.wholeNumberValue! + 1) % 10)"
  #expect(throws: BarcodeError.invalidCheckDigit) { try format.validate(String(wrongDigit)) }
  for invalid in [String(value.dropLast()), value + "0", "x" + value.dropFirst()] {
    #expect(throws: BarcodeError.needsDigits(count: value.count)) { try format.validate(invalid) }
  }
}

@Test(arguments: BarcodeFormat.allCases) func `empty and overlong values are rejected`(
  format: BarcodeFormat
) throws {
  #expect(throws: BarcodeError.tooLong) {
    try format.validate(String(repeating: "0", count: 4097))
  }
  if format == .none {
    try format.validate("")
  } else {
    #expect(throws: BarcodeError.empty) { try format.validate("") }
  }
}

@Test(arguments: [
  (
    BarcodeFormat.ean13,
    "\u{FF15}\u{FF19}\u{FF10}\u{FF11}\u{FF12}\u{FF13}\u{FF14}\u{FF11}\u{FF12}\u{FF13}\u{FF14}\u{FF15}\u{FF17}",
    BarcodeError.needsDigits(count: 13)
  ),
  (.ean13, "590123 123457", .needsDigits(count: 13)),
  (.upcE, "21234565", .invalidNumberSystem),
  (.itf, "123", .needsEvenDigits),
  (.itf, "12ab", .needsEvenDigits),
  (.itf, String(repeating: "0", count: 82), .tooLong),
  (.codabar, "123456", .invalidCodabar),
  (.codabar, "A123E", .invalidCodabar),
  (.codabar, "A12xB", .invalidCodabar),
  (.codabar, "AB", .invalidCodabar),
  (.codabar, "a123b", .invalidCodabar),
  (.code39, "lower", .unsupportedCharacters),
  (.code39, "A*B", .unsupportedCharacters),
  (.code39, String(repeating: "A", count: 81), .tooLong),
  (.code93, "\u{E9}", .unsupportedCharacters),
  (.code128, "\u{E9}", .unsupportedCharacters),
  (.qrCode, String(repeating: "x", count: 2332), .tooLong),
  (.aztec, String(repeating: "0", count: 4000), .tooLong),
  (.pdf417, String(repeating: "\u{E9}", count: 600), .tooLong),
  (.dataMatrix, String(repeating: "0", count: 2609), .tooLong),
]) func `unencodable values are rejected`(format: BarcodeFormat, value: String, error: BarcodeError)
{
  #expect(throws: error) { try format.validate(value) }
}
