// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// ISO/IEC 18004 at error correction level M. Text beyond ASCII is marked as UTF-8.
enum QRCode {
  private enum Mode {
    case numeric, alphanumeric, byte

    var indicator: Int {
      switch self {
      case .numeric: 1
      case .alphanumeric: 2
      case .byte: 4
      }
    }

    func countBits(version: Int) -> Int {
      let group = version < 10 ? 0 : version < 27 ? 1 : 2
      return switch self {
      case .numeric: [10, 12, 14][group]
      case .alphanumeric: [9, 11, 13][group]
      case .byte: [8, 16, 16][group]
      }
    }
  }

  static func symbol(for value: [UInt8]) throws -> BarcodeSymbol {
    let mode: Mode =
      if value.allSatisfy(\.isDigit) { .numeric } else if value.allSatisfy(alphabet.contains) {
        .alphanumeric
      } else { .byte }
    var header: [Bool] = []
    if value.contains(where: { $0 >= 128 }) { header.append(bits: utf8Designator, count: 12) }
    header.append(bits: mode.indicator, count: 4)
    let payload = payload(for: value, mode: mode)

    guard
      let version = (1...40).first(where: { version in
        header.count + mode.countBits(version: version) + payload.count
          <= dataCodewordCount(version: version) * 8
          && value.count < 1 << mode.countBits(version: version)
      })
    else { throw BarcodeError.tooLong }

    var bits = header
    bits.append(bits: value.count, count: mode.countBits(version: version))
    bits += payload
    let capacity = dataCodewordCount(version: version)
    bits.append(bits: 0, count: min(4, capacity * 8 - bits.count))
    bits.append(bits: 0, count: (8 - bits.count % 8) % 8)
    var data = bits.words(of: 8)
    for index in 0..<capacity - data.count {
      data.append(index.isMultiple(of: 2) ? 0xEC : 0x11)
    }
    return drawn(interleaved(data, version: version), version: version)
  }

  private static func payload(for value: [UInt8], mode: Mode) -> [Bool] {
    var bits: [Bool] = []
    switch mode {
    case .numeric:
      for start in stride(from: 0, to: value.count, by: 3) {
        let digits = value[start..<min(start + 3, value.count)]
        bits.append(bits: digits.number, count: digits.count * 3 + 1)
      }
    case .alphanumeric:
      let values = value.map { alphabet.firstIndex(of: $0)! }
      for start in stride(from: 0, to: values.count, by: 2) {
        if start + 1 < values.count {
          bits.append(bits: values[start] * 45 + values[start + 1], count: 11)
        } else {
          bits.append(bits: values[start], count: 6)
        }
      }
    case .byte:
      for byte in value { bits.append(bits: Int(byte), count: 8) }
    }
    return bits
  }

  private static func codewordCount(version: Int) -> Int {
    var modules = (16 * version + 128) * version + 64
    if version >= 2 {
      let alignments = version / 7 + 2
      modules -= (25 * alignments - 10) * alignments - 55
      if version >= 7 { modules -= 36 }
    }
    return modules / 8
  }

  private static func dataCodewordCount(version: Int) -> Int {
    codewordCount(version: version) - checkCodewordsPerBlock[version - 1] * blockCounts[version - 1]
  }

  private static func interleaved(_ data: [Int], version: Int) -> [Int] {
    let blockCount = blockCounts[version - 1]
    let checkCount = checkCodewordsPerBlock[version - 1]
    let shortLength = data.count / blockCount
    let shortBlocks = blockCount - data.count % blockCount
    let code = ReedSolomon(
      fieldSize: 256, polynomial: 0x11D, firstRoot: 0, checkCount: checkCount)
    var blocks: [ArraySlice<Int>] = []
    var start = 0
    for block in 0..<blockCount {
      let end = start + shortLength + (block < shortBlocks ? 0 : 1)
      blocks.append(data[start..<end])
      start = end
    }
    let checks = blocks.map { code.checkWords(for: $0) }
    var result: [Int] = []
    for index in 0...shortLength {
      for block in blocks where index < block.count {
        result.append(block[block.startIndex + index])
      }
    }
    for index in 0..<checkCount {
      for check in checks { result.append(check[index]) }
    }
    return result
  }

  private static func drawn(_ codewords: [Int], version: Int) -> BarcodeSymbol {
    let size = version * 4 + 17
    var symbol = BarcodeSymbol(width: size, height: size, quietZone: .all(4))
    var reserved = symbol
    drawFunctionPatterns(version: version, on: &symbol, reserving: &reserved)
    drawFormat(mask: 0, on: &symbol, reserving: &reserved)
    drawData(codewords, on: &symbol, around: reserved)

    var best = symbol
    var lowestPenalty = Int.max
    for mask in 0..<8 {
      var candidate = symbol
      for row in 0..<size {
        for column in 0..<size where !reserved[column, row] && inverts(mask, row, column) {
          candidate[column, row].toggle()
        }
      }
      drawFormat(mask: mask, on: &candidate, reserving: &reserved)
      let penalty = penalty(of: candidate)
      if penalty < lowestPenalty {
        lowestPenalty = penalty
        best = candidate
      }
    }
    return best
  }

  private static func drawFunctionPatterns(
    version: Int, on symbol: inout BarcodeSymbol, reserving reserved: inout BarcodeSymbol
  ) {
    let size = symbol.width
    for index in 0..<size {
      symbol[index, 6] = index.isMultiple(of: 2)
      symbol[6, index] = index.isMultiple(of: 2)
      reserved[index, 6] = true
      reserved[6, index] = true
    }
    for (centerColumn, centerRow) in [(3, 3), (size - 4, 3), (3, size - 4)] {
      for row in max(centerRow - 4, 0)...min(centerRow + 4, size - 1) {
        for column in max(centerColumn - 4, 0)...min(centerColumn + 4, size - 1) {
          let distance = max(abs(column - centerColumn), abs(row - centerRow))
          symbol[column, row] = distance != 2 && distance != 4
          reserved[column, row] = true
        }
      }
    }
    let centers = alignmentCenters(version: version)
    for (rowIndex, centerRow) in centers.enumerated() {
      for (columnIndex, centerColumn) in centers.enumerated() {
        let last = centers.count - 1
        if [[0, 0], [0, last], [last, 0]].contains([rowIndex, columnIndex]) { continue }
        for row in centerRow - 2...centerRow + 2 {
          for column in centerColumn - 2...centerColumn + 2 {
            symbol[column, row] = max(abs(column - centerColumn), abs(row - centerRow)) != 1
            reserved[column, row] = true
          }
        }
      }
    }
    if version >= 7 {
      let bits = version << 12 | remainder(of: version, checkBits: 12, polynomial: 0x1F25)
      for index in 0..<18 {
        let long = index / 3
        let short = size - 11 + index % 3
        for (column, row) in [(long, short), (short, long)] {
          symbol[column, row] = bits >> index & 1 == 1
          reserved[column, row] = true
        }
      }
    }
  }

  private static func alignmentCenters(version: Int) -> [Int] {
    if version == 1 { return [] }
    let count = version / 7 + 2
    let step = version == 32 ? 26 : (version * 4 + count * 2 + 1) / (count * 2 - 2) * 2
    return [6] + (0..<count - 1).reversed().map { version * 4 + 10 - $0 * step }
  }

  private static func drawFormat(
    mask: Int, on symbol: inout BarcodeSymbol, reserving reserved: inout BarcodeSymbol
  ) {
    let size = symbol.width
    // Level M is 00, so the data is the mask alone.
    let bits = (mask << 10 | remainder(of: mask, checkBits: 10, polynomial: 0x537)) ^ 0x5412
    for index in 0..<15 {
      let first =
        switch index {
        case 0...5: (8, index)
        case 6: (8, 7)
        case 7: (8, 8)
        case 8: (7, 8)
        default: (14 - index, 8)
        }
      let second = index < 8 ? (size - 1 - index, 8) : (8, size - 15 + index)
      for (column, row) in [first, second] {
        symbol[column, row] = bits >> index & 1 == 1
        reserved[column, row] = true
      }
    }
    symbol[8, size - 8] = true
    reserved[8, size - 8] = true
  }

  private static func remainder(of data: Int, checkBits: Int, polynomial: Int) -> Int {
    (0..<checkBits).reduce(data) { value, _ in
      value << 1 ^ (value >> (checkBits - 1) & 1) * polynomial
    }
  }

  private static func drawData(
    _ codewords: [Int], on symbol: inout BarcodeSymbol, around reserved: BarcodeSymbol
  ) {
    let size = symbol.width
    var index = 0
    for (pair, right) in ([Int](stride(from: size - 1, to: 6, by: -2)) + [5, 3, 1]).enumerated() {
      for step in 0..<size {
        let row = pair.isMultiple(of: 2) ? size - 1 - step : step
        for column in [right, right - 1]
        where !reserved[column, row] && index < codewords.count * 8 {
          symbol[column, row] = codewords[index / 8] >> (7 - index % 8) & 1 == 1
          index += 1
        }
      }
    }
  }

  private static func inverts(_ mask: Int, _ row: Int, _ column: Int) -> Bool {
    switch mask {
    case 0: (row + column) % 2 == 0
    case 1: row % 2 == 0
    case 2: column % 3 == 0
    case 3: (row + column) % 3 == 0
    case 4: (row / 2 + column / 3) % 2 == 0
    case 5: row * column % 2 + row * column % 3 == 0
    case 6: (row * column % 2 + row * column % 3) % 2 == 0
    default: ((row + column) % 2 + row * column % 3) % 2 == 0
    }
  }

  private static func penalty(of symbol: BarcodeSymbol) -> Int {
    let size = symbol.width
    var penalty = 0
    var dark = 0
    for line in 0..<size {
      penalty += linePenalty((0..<size).map { symbol[$0, line] })
      penalty += linePenalty((0..<size).map { symbol[line, $0] })
      for column in 0..<size where symbol[column, line] { dark += 1 }
    }
    for row in 0..<size - 1 {
      for column in 0..<size - 1 {
        let color = symbol[column, row]
        if symbol[column + 1, row] == color, symbol[column, row + 1] == color,
          symbol[column + 1, row + 1] == color
        {
          penalty += 3
        }
      }
    }
    return penalty + abs(dark * 20 - size * size * 10) / (size * size) * 10
  }

  private static func linePenalty(_ line: [Bool]) -> Int {
    var penalty = 0
    var run = 0
    // The quiet zone counts as the light area beside a finder-like pattern.
    var window = 0
    let padded = line + [false, false, false, false]
    for (index, module) in padded.enumerated() {
      window = (window << 1 | (module ? 1 : 0)) & 0x7FF
      if window == 0b000_0101_1101 || window == 0b101_1101_0000 { penalty += 40 }
      guard index < line.count else { continue }
      run = index > 0 && line[index - 1] == module ? run + 1 : 1
      if run == 5 { penalty += 3 } else if run > 5 { penalty += 1 }
    }
    return penalty
  }

  private static let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:".utf8)
  // The ECI mode indicator and assignment 26.
  private static let utf8Designator = 0x71A

  private static let checkCodewordsPerBlock = [
    10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26,
    26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28,
  ]
  private static let blockCounts = [
    1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16,
    17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49,
  ]
}
