// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// EAN-13, EAN-8, UPC-A, and UPC-E, from ISO/IEC 15420.
enum Retail {
  private enum NumberSet {
    case a, b, c
  }

  static func ean13(_ value: [UInt8]) throws -> BarcodeSymbol {
    try checkDigits(of: value, count: 13)
    return thirteenDigits(value, quietZone: .sides(11, 7))
  }

  static func upcA(_ value: [UInt8]) throws -> BarcodeSymbol {
    try checkDigits(of: value, count: 12)
    return thirteenDigits([UInt8(ascii: "0")] + value, quietZone: .sides(9, 9))
  }

  static func ean8(_ value: [UInt8]) throws -> BarcodeSymbol {
    try checkDigits(of: value, count: 8)
    var modules: [Bool] = []
    modules.append(pattern: "101")
    for byte in value[..<4] { append(byte, from: .a, to: &modules) }
    modules.append(pattern: "01010")
    for byte in value[4...] { append(byte, from: .c, to: &modules) }
    modules.append(pattern: "101")
    return BarcodeSymbol(linear: modules, quietZone: .sides(7, 7))
  }

  static func upcE(_ value: [UInt8]) throws -> BarcodeSymbol {
    try requireDigits(value, count: 8)
    guard value[0].digit <= 1 else { throw BarcodeError.invalidNumberSystem }
    guard hasCheckDigit(expandedUPCE(value)) else { throw BarcodeError.invalidCheckDigit }
    var modules: [Bool] = []
    modules.append(pattern: "101")
    for (byte, usesA) in zip(value[1...6], upcEParity[value[7].digit]) {
      append(byte, from: usesA == (value[0].digit == 0) ? .a : .b, to: &modules)
    }
    modules.append(pattern: "010101")
    return BarcodeSymbol(linear: modules, quietZone: .sides(9, 7))
  }

  private static func requireDigits(_ value: [UInt8], count: Int) throws {
    guard value.count == count, value.allSatisfy(\.isDigit) else {
      throw BarcodeError.needsDigits(count: count)
    }
  }

  static func checkDigits(of value: [UInt8], count: Int) throws {
    try requireDigits(value, count: count)
    guard hasCheckDigit(value) else { throw BarcodeError.invalidCheckDigit }
  }

  private static func hasCheckDigit(_ value: [UInt8]) -> Bool {
    value.reversed().enumerated().reduce(0) { sum, next in
      sum + next.element.digit * (next.offset.isMultiple(of: 2) ? 1 : 3)
    }.isMultiple(of: 10)
  }

  private static func expandedUPCE(_ value: [UInt8]) -> [UInt8] {
    let digits = value[1...6]
    let zeroes = { (count: Int) in [UInt8](repeating: UInt8(ascii: "0"), count: count) }
    let middle: [UInt8] =
      switch value[6].digit {
      case 0...2: digits[1...2] + [value[6]] + zeroes(4) + digits[3...5]
      case 3: digits[1...3] + zeroes(5) + digits[4...5]
      case 4: digits[1...4] + zeroes(5) + digits[5...5]
      default: digits[1...5] + zeroes(4) + [value[6]]
      }
    return [value[0]] + middle + [value[7]]
  }

  private static func thirteenDigits(
    _ value: [UInt8], quietZone: BarcodeSymbol.QuietZone
  ) -> BarcodeSymbol {
    var modules: [Bool] = []
    modules.append(pattern: "101")
    for (byte, usesA) in zip(value[1...6], ean13Parity[value[0].digit]) {
      append(byte, from: usesA ? .a : .b, to: &modules)
    }
    modules.append(pattern: "01010")
    for byte in value[7...] { append(byte, from: .c, to: &modules) }
    modules.append(pattern: "101")
    return BarcodeSymbol(linear: modules, quietZone: quietZone)
  }

  private static func append(_ byte: UInt8, from set: NumberSet, to modules: inout [Bool]) {
    let pattern = setA[byte.digit]
    switch set {
    case .a: modules += pattern
    case .b: modules += pattern.reversed().map { !$0 }
    case .c: modules += pattern.map { !$0 }
    }
  }

  private static let setA = [
    "0001101", "0011001", "0010011", "0111101", "0100011",
    "0110001", "0101111", "0111011", "0110111", "0001011",
  ].map { $0.utf8.map { $0 == UInt8(ascii: "1") } }

  private static let ean13Parity = [
    "AAAAAA", "AABABB", "AABBAB", "AABBBA", "ABAABB",
    "ABBAAB", "ABBBAA", "ABABAB", "ABABBA", "ABBABA",
  ].map { $0.utf8.map { $0 == UInt8(ascii: "A") } }

  private static let upcEParity = [
    "BBBAAA", "BBABAA", "BBAABA", "BBAAAB", "BABBAA",
    "BAABBA", "BAAABB", "BABABA", "BABAAB", "BAABAB",
  ].map { $0.utf8.map { $0 == UInt8(ascii: "A") } }
}
