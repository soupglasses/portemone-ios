// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

// Longer linear codes are too dense to scan.
private let maximumCharacters = 80

/// The characters that Code 39 and Code 93 share.
private let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%".utf8)

/// ISO/IEC 16388, without the optional full ASCII mode, which a reader cannot detect.
enum Code39 {
  static func symbol(for value: [UInt8]) throws -> BarcodeSymbol {
    guard value.count <= maximumCharacters else { throw BarcodeError.tooLong }
    var modules: [Bool] = []
    modules.append(wideElements: startStop, of: 9)
    for byte in value {
      guard let index = alphabet.firstIndex(of: byte) else {
        throw BarcodeError.unsupportedCharacters
      }
      modules.append(false)
      modules.append(wideElements: patterns[index], of: 9)
    }
    modules.append(false)
    modules.append(wideElements: startStop, of: 9)
    return BarcodeSymbol(linear: modules, quietZone: .sides(10, 10))
  }

  private static let startStop = 0x094
  private static let patterns = [
    0x034, 0x121, 0x061, 0x160, 0x031, 0x130, 0x070, 0x025, 0x124, 0x064,
    0x109, 0x049, 0x148, 0x019, 0x118, 0x058, 0x00D, 0x10C, 0x04C, 0x01C,
    0x103, 0x043, 0x142, 0x013, 0x112, 0x052, 0x007, 0x106, 0x046, 0x016,
    0x181, 0x0C1, 0x1C0, 0x091, 0x190, 0x0D0,
    0x085, 0x184, 0x0C4, 0x0A8, 0x0A2, 0x08A, 0x02A,
  ]
}

/// ANSI/AIM BC5, with its built-in full ASCII characters.
enum Code93 {
  static func symbol(for value: [UInt8]) throws -> BarcodeSymbol {
    var values = try value.flatMap(values(for:))
    guard values.count <= maximumCharacters else { throw BarcodeError.tooLong }
    values.append(checkCharacter(for: values, maximumWeight: 20))
    values.append(checkCharacter(for: values, maximumWeight: 15))
    var modules: [Bool] = []
    modules.append(bits: startStop, count: 9)
    for value in values { modules.append(bits: patterns[value], count: 9) }
    modules.append(bits: startStop, count: 9)
    modules.append(true)
    return BarcodeSymbol(linear: modules, quietZone: .sides(10, 10))
  }

  private static func values(for byte: UInt8) throws -> [Int] {
    if let index = alphabet.firstIndex(of: byte) { return [index] }
    let code = Int(byte)
    let (shift, letter) =
      switch code {
      case 0: (percentShift, 20)
      case 1...26: (dollarShift, code - 1)
      case 27...31: (percentShift, code - 27)
      case 33...44: (slashShift, code - 33)
      case 58: (slashShift, 25)
      case 59...63: (percentShift, code - 59 + 5)
      case 64: (percentShift, 21)
      case 91...95: (percentShift, code - 91 + 10)
      case 96: (percentShift, 22)
      case 97...122: (plusShift, code - 97)
      case 123...127: (percentShift, code - 123 + 15)
      default: throw BarcodeError.unsupportedCharacters
      }
    return [shift, letter + 10]
  }

  private static func checkCharacter(for values: [Int], maximumWeight: Int) -> Int {
    values.reversed().enumerated().reduce(0) { sum, next in
      sum + next.element * (next.offset % maximumWeight + 1)
    } % 47
  }

  private static let dollarShift = 43
  private static let percentShift = 44
  private static let slashShift = 45
  private static let plusShift = 46
  private static let startStop = 0x15E
  private static let patterns = [
    0x114, 0x148, 0x144, 0x142, 0x128, 0x124, 0x122, 0x150, 0x112, 0x10A,
    0x1A8, 0x1A4, 0x1A2, 0x194, 0x192, 0x18A, 0x168, 0x164, 0x162, 0x134,
    0x11A, 0x158, 0x14C, 0x146, 0x12C, 0x116, 0x1B4, 0x1B2, 0x1AC, 0x1A6,
    0x196, 0x19A, 0x16C, 0x166, 0x136, 0x13A,
    0x12E, 0x1D4, 0x1D2, 0x1CA, 0x16E, 0x176, 0x1AE,
    0x126, 0x1DA, 0x1D6, 0x132,
  ]
}

/// Interleaved 2 of 5, from ISO/IEC 16390.
enum Interleaved {
  static func itf(_ value: [UInt8]) throws -> BarcodeSymbol {
    guard value.count.isMultiple(of: 2), value.allSatisfy(\.isDigit) else {
      throw BarcodeError.needsEvenDigits
    }
    guard value.count <= maximumCharacters else { throw BarcodeError.tooLong }
    var modules: [Bool] = []
    modules.append(widths: [1, 1, 1, 1])
    for index in stride(from: 0, to: value.count, by: 2) {
      let bars = patterns[value[index].digit]
      let spaces = patterns[value[index + 1].digit]
      let interleaved = (0..<5).reduce(0) { result, element in
        result << 2 | (bars >> (4 - element) & 1) << 1 | spaces >> (4 - element) & 1
      }
      modules.append(wideElements: interleaved, of: 10)
    }
    modules.append(widths: [wideElementWidth, 1, 1])
    return BarcodeSymbol(linear: modules, quietZone: .sides(10, 10))
  }

  static func itf14(_ value: [UInt8]) throws -> BarcodeSymbol {
    try Retail.checkDigits(of: value, count: 14)
    return try itf(value)
  }

  private static let patterns = [
    0b00110, 0b10001, 0b01001, 0b11000, 0b00101, 0b10100, 0b01100, 0b00011, 0b10010, 0b01010,
  ]
}

/// ANSI/AIM BC3. The value carries its own start and stop letters.
enum Codabar {
  static func symbol(for value: [UInt8]) throws -> BarcodeSymbol {
    let letters = UInt8(ascii: "A")...UInt8(ascii: "D")
    guard value.count >= 3, letters.contains(value[0]), letters.contains(value[value.count - 1]),
      value[1..<value.count - 1].allSatisfy(alphabet.prefix(16).contains)
    else { throw BarcodeError.invalidCodabar }
    var modules: [Bool] = []
    for (position, byte) in value.enumerated() {
      if position > 0 { modules.append(false) }
      modules.append(wideElements: patterns[alphabet.firstIndex(of: byte)!], of: 7)
    }
    return BarcodeSymbol(linear: modules, quietZone: .sides(10, 10))
  }

  private static let alphabet = Array("0123456789-$:/.+ABCD".utf8)
  private static let patterns = [
    0x03, 0x06, 0x09, 0x60, 0x12, 0x42, 0x21, 0x24, 0x30, 0x48,
    0x0C, 0x18, 0x45, 0x51, 0x54, 0x15, 0x1A, 0x29, 0x0B, 0x0E,
  ]
}
