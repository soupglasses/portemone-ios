// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// ISO/IEC 15438 at its recommended error correction levels. Text beyond ASCII is marked as UTF-8.
enum PDF417 {
  private enum Compaction {
    case text, numeric, byte
  }

  static func symbol(for value: [UInt8]) throws -> BarcodeSymbol {
    let content = codewords(for: value)
    let level =
      switch content.count + 1 {
      case ...40: 2
      case ...160: 3
      case ...320: 4
      case ...863: 5
      default: throw BarcodeError.tooLong
      }
    let checkCount = 2 << level
    let total = content.count + 1 + checkCount
    guard let (columns, rows) = dimensions(for: total) else { throw BarcodeError.tooLong }
    let dataCount = columns * rows - checkCount
    var data = [dataCount] + content
    data += Array(repeating: latchToText, count: dataCount - data.count)
    return drawn(
      data + checkCodewords(for: data, count: checkCount), columns: columns, rows: rows,
      level: level)
  }

  private static func dimensions(for total: Int) -> (columns: Int, rows: Int)? {
    (1...30)
      .map { (columns: $0, rows: max((total + $0 - 1) / $0, 3)) }
      .filter { $0.rows <= 90 && $0.rows * $0.columns <= 928 }
      .min { abs(aspectRatio($0) - 3) < abs(aspectRatio($1) - 3) }
  }

  private static func aspectRatio(_ dimensions: (columns: Int, rows: Int)) -> Double {
    Double(dimensions.columns * 17 + 69) / Double(dimensions.rows * rowHeight)
  }

  private static func codewords(for value: [UInt8]) -> [Int] {
    var codewords: [Int] = []
    if value.contains(where: { $0 >= 128 }) { codewords += utf8Designator }
    var current = Compaction.text
    var rest = value[...]
    while !rest.isEmpty {
      let (compaction, count) = nextRun(in: rest)
      let run = rest.prefix(count)
      rest = rest.dropFirst(count)
      switch compaction {
      case .text:
        if current != .text { codewords.append(latchToText) }
        codewords += text(run)
      case .numeric:
        codewords.append(latchToNumeric)
        codewords += numeric(run)
      case .byte:
        codewords.append(count.isMultiple(of: 6) ? latchToFullBytes : latchToBytes)
        codewords += bytes(run)
      }
      current = compaction
    }
    return codewords
  }

  private static func nextRun(in rest: ArraySlice<UInt8>) -> (Compaction, Int) {
    let digits = digitCount(rest)
    if digits >= 13 { return (.numeric, digits) }
    let characters = textCount(rest)
    if characters >= 5 || characters == rest.count { return (.text, characters) }
    var count = 1
    while count < rest.count {
      let remaining = rest.dropFirst(count)
      if digitCount(remaining) >= 13 || textCount(remaining) >= 5 { break }
      count += 1
    }
    return (.byte, count)
  }

  private static func digitCount(_ bytes: ArraySlice<UInt8>) -> Int {
    bytes.prefix(while: \.isDigit).count
  }

  /// The characters to write as text, up to the next run worth numeric compaction.
  private static func textCount(_ bytes: ArraySlice<UInt8>) -> Int {
    var count = 0
    var digits = 0
    for byte in bytes {
      guard isText(byte) else { break }
      count += 1
      digits = byte.isDigit ? digits + 1 : 0
      if digits == 13 { return count - 13 }
    }
    return count
  }

  private static func isText(_ byte: UInt8) -> Bool {
    (32...126).contains(byte) || [9, 10, 13].contains(byte)
  }

  private static func text(_ run: ArraySlice<UInt8>) -> [Int] {
    var values: [Int] = []
    var submode = Submode.alpha
    for (offset, byte) in zip(run.indices, run) {
      while submode.value(of: byte) == nil {
        if submode == .punctuation {
          values.append(29)
          submode = .alpha
        } else if submode != .lower, Submode.lower.value(of: byte) != nil {
          values.append(27)
          submode = .lower
        } else if submode == .mixed, Submode.alpha.value(of: byte) != nil {
          values.append(28)
          submode = .alpha
        } else if let value = Submode.alpha.value(of: byte) {
          values += [27, value]
          break
        } else if submode != .mixed, Submode.mixed.value(of: byte) != nil {
          values.append(28)
          submode = .mixed
        } else if submode == .mixed, offset + 1 < run.endIndex,
          Submode.punctuation.value(of: run[offset + 1]) != nil
        {
          values.append(25)
          submode = .punctuation
        } else {
          values += [29, Submode.punctuation.value(of: byte)!]
          break
        }
      }
      if let value = submode.value(of: byte) { values.append(value) }
    }
    if !values.count.isMultiple(of: 2) { values.append(29) }
    return stride(from: 0, to: values.count, by: 2).map { values[$0] * 30 + values[$0 + 1] }
  }

  private enum Submode {
    case alpha, lower, mixed, punctuation

    func value(of byte: UInt8) -> Int? {
      switch self {
      case .alpha:
        byte == 32 ? 26 : (65...90).contains(byte) ? Int(byte) - 65 : nil
      case .lower:
        byte == 32 ? 26 : (97...122).contains(byte) ? Int(byte) - 97 : nil
      case .mixed:
        byte == 32 ? 26 : Self.mixedCharacters.firstIndex(of: byte)
      case .punctuation:
        Self.punctuationCharacters.firstIndex(of: byte)
      }
    }

    private static let mixedCharacters = Array("0123456789&\r\t,:#-.$/+%*=^".utf8)
    private static let punctuationCharacters = Array(
      ";<>@[\\]_`~!\r\t,:\n-.$/\"|*()?{}'".utf8)
  }

  private static func numeric(_ run: ArraySlice<UInt8>) -> [Int] {
    var codewords: [Int] = []
    var rest = run
    while !rest.isEmpty {
      // A leading 1 keeps leading zeroes.
      var number = [1] + rest.prefix(44).map(\.digit)
      rest = rest.dropFirst(44)
      var group: [Int] = []
      while !number.isEmpty {
        var remainder = 0
        var quotient: [Int] = []
        for digit in number {
          let value = remainder * 10 + digit
          if !quotient.isEmpty || value >= 900 { quotient.append(value / 900) }
          remainder = value % 900
        }
        group.append(remainder)
        number = quotient
      }
      codewords += group.reversed()
    }
    return codewords
  }

  private static func bytes(_ run: ArraySlice<UInt8>) -> [Int] {
    var codewords: [Int] = []
    var rest = run
    while rest.count >= 6 {
      var number = rest.prefix(6).reduce(0) { $0 << 8 | Int($1) }
      rest = rest.dropFirst(6)
      var group: [Int] = []
      for _ in 0..<5 {
        group.append(number % 900)
        number /= 900
      }
      codewords += group.reversed()
    }
    return codewords + rest.map(Int.init)
  }

  private static func checkCodewords(for data: [Int], count: Int) -> [Int] {
    var generator = [1]
    var root = 1
    for _ in 0..<count {
      root = root * 3 % 929
      var product = generator + [0]
      for (index, coefficient) in generator.enumerated() {
        product[index + 1] = (product[index + 1] + (929 - root) * coefficient) % 929
      }
      generator = product
    }
    var remainder = Array(repeating: 0, count: count)
    for word in data {
      let factor = (word + remainder[0]) % 929
      remainder.removeFirst()
      remainder.append(0)
      for index in 0..<count {
        remainder[index] = (remainder[index] + (929 - factor) * generator[index + 1]) % 929
      }
    }
    return remainder.map { (929 - $0) % 929 }
  }

  private static func drawn(
    _ codewords: [Int], columns: Int, rows: Int, level: Int
  ) -> BarcodeSymbol {
    var symbol = BarcodeSymbol(
      width: columns * 17 + 69, height: rows * rowHeight, quietZone: .all(2))
    for row in 0..<rows {
      let cluster = row % 3
      let indicators = [(rows - 1) / 3, level * 3 + (rows - 1) % 3, columns - 1]
      let left = row / 3 * 30 + indicators[cluster]
      let right = row / 3 * 30 + indicators[(cluster + 2) % 3]
      var modules: [Bool] = []
      modules.append(bits: 0x1FEA8, count: 17)
      for codeword in [left] + codewords[row * columns..<(row + 1) * columns] + [right] {
        modules.append(bits: Int(PDF417Patterns.clusters[cluster][codeword]), count: 17)
      }
      modules.append(bits: 0x3FA29, count: 18)
      for (column, module) in modules.enumerated() {
        for line in 0..<rowHeight { symbol[column, row * rowHeight + line] = module }
      }
    }
    return symbol
  }

  private static let rowHeight = 3
  private static let latchToText = 900
  private static let latchToBytes = 901
  private static let latchToNumeric = 902
  private static let latchToFullBytes = 924
  // The character set ECI codeword and assignment 26.
  private static let utf8Designator = [927, 26]
}
