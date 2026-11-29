// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-FileCopyrightText: 2006 Jeremias Maerki
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved AND Apache-2.0
//
// The module placement is adapted from ZXing 3.5.3
// (core/src/main/java/com/google/zxing/datamatrix/encoder/DefaultPlacement.java,
// https://github.com/zxing/zxing, Apache-2.0), rewritten in Swift.

/// Square ECC 200 symbols from ISO/IEC 16022. Text beyond ASCII is marked as UTF-8.
enum DataMatrix {
  private struct Size {
    let dataCount: Int
    let checkCount: Int
    let regionSize: Int
    let regionsPerSide: Int
    let blockCount: Int

    var mappingSize: Int { regionSize * regionsPerSide }
    var symbolSize: Int { (regionSize + 2) * regionsPerSide }
  }

  static func symbol(for value: [UInt8]) throws -> BarcodeSymbol {
    var candidates: [[Int]]
    if value.allSatisfy({ $0 < 128 }) {
      candidates = [
        ascii(value), tripled(value, latch: 230, upper: true),
        tripled(value, latch: 239, upper: false), base256(value, after: []),
      ]
    } else {
      candidates = [utf8Designator + ascii(value), base256(value, after: utf8Designator)]
    }
    var codewords = candidates.min { $0.count < $1.count }!
    guard let size = sizes.first(where: { $0.dataCount >= codewords.count }) else {
      throw BarcodeError.tooLong
    }
    if codewords.count < size.dataCount { codewords.append(pad) }
    while codewords.count < size.dataCount {
      let padded = pad + 149 * (codewords.count + 1) % 253 + 1
      codewords.append(padded > 254 ? padded - 254 : padded)
    }
    return drawn(codewords + checkCodewords(for: codewords, size: size), size: size)
  }

  private static func ascii(_ value: some RandomAccessCollection<UInt8>) -> [Int] {
    var codewords: [Int] = []
    var rest = value[...]
    while let byte = rest.popFirst() {
      if byte.isDigit, let next = rest.first, next.isDigit {
        rest.removeFirst()
        codewords.append(130 + byte.digit * 10 + next.digit)
      } else if byte < 128 {
        codewords.append(Int(byte) + 1)
      } else {
        codewords += [235, Int(byte) - 127]
      }
    }
    return codewords
  }

  /// C40 or Text for as much of the value as fills whole triples, and ASCII for the rest.
  private static func tripled(_ value: [UInt8], latch: Int, upper: Bool) -> [Int] {
    var values: [Int] = []
    var valueCount = 0
    var byteCount = 0
    for (index, byte) in value.enumerated() {
      values += tripleValues(for: byte, upper: upper)
      if values.count.isMultiple(of: 3) {
        valueCount = values.count
        byteCount = index + 1
      }
    }
    var codewords = [latch]
    for start in stride(from: 0, to: valueCount, by: 3) {
      let packed = values[start] * 1600 + values[start + 1] * 40 + values[start + 2] + 1
      codewords += [packed / 256, packed % 256]
    }
    return codewords + [254] + ascii(value[byteCount...])
  }

  private static func tripleValues(for byte: UInt8, upper: Bool) -> [Int] {
    let code = Int(byte)
    return switch code {
    case 32: [3]
    case 48...57: [code - 44]
    case 65...90: upper ? [code - 51] : [2, code - 64]
    case 97...122: upper ? [2, code - 96] : [code - 83]
    case 0...31: [0, code]
    case 33...47: [1, code - 33]
    case 58...64: [1, code - 43]
    case 91...95: [1, code - 69]
    default: [2, code - 96]
    }
  }

  private static func base256(_ value: [UInt8], after prefix: [Int]) -> [Int] {
    var codewords = prefix + [231]
    let length = value.count < 250 ? [value.count] : [value.count / 250 + 249, value.count % 250]
    for plain in length + value.map(Int.init) {
      codewords.append((plain + 149 * (codewords.count + 1) % 255 + 1) % 256)
    }
    return codewords
  }

  private static func checkCodewords(for codewords: [Int], size: Size) -> [Int] {
    let perBlock = size.checkCount / size.blockCount
    let code = ReedSolomon(fieldSize: 256, polynomial: 0x12D, firstRoot: 1, checkCount: perBlock)
    let blocks = (0..<size.blockCount).map { block in
      code.checkWords(
        for: stride(from: block, to: codewords.count, by: size.blockCount).map { codewords[$0] })
    }
    return (0..<perBlock).flatMap { index in blocks.map { $0[index] } }
  }

  private static func drawn(_ codewords: [Int], size: Size) -> BarcodeSymbol {
    let mapping = placed(codewords, size: size.mappingSize)
    var symbol = BarcodeSymbol(
      width: size.symbolSize, height: size.symbolSize, quietZone: .all(1))
    let pitch = size.regionSize + 2
    for row in 0..<symbol.height {
      for column in 0..<symbol.width {
        let (x, y) = (column % pitch, row % pitch)
        symbol[column, row] =
          if x == 0 || y == pitch - 1 {
            true
          } else if y == 0 {
            x.isMultiple(of: 2)
          } else if x == pitch - 1 {
            !y.isMultiple(of: 2)
          } else {
            mapping[row - row / pitch * 2 - 1][column - column / pitch * 2 - 1]
          }
      }
    }
    return symbol
  }

  private static func placed(_ codewords: [Int], size: Int) -> [[Bool]] {
    var modules = Array(repeating: [Bool?](repeating: nil, count: size), count: size)
    var rest = codewords[...]

    /// Places the next codeword at these row and column pairs, leading bit first.
    func place(_ positions: [(Int, Int)]) {
      let codeword = rest.removeFirst()
      for (bit, position) in positions.enumerated() {
        var (row, column) = position
        if row < 0 {
          row += size
          column += 4 - (size + 4) % 8
        }
        if column < 0 {
          column += size
          row += 4 - (size + 4) % 8
        }
        modules[row][column] = codeword >> (7 - bit) & 1 == 1
      }
    }
    func placeUtah(_ row: Int, _ column: Int) {
      place([
        (row - 2, column - 2), (row - 2, column - 1), (row - 1, column - 2), (row - 1, column - 1),
        (row - 1, column), (row, column - 2), (row, column - 1), (row, column),
      ])
    }

    var row = 4
    var column = 0
    let last = size - 1
    repeat {
      if row == size, column == 0 {
        place([
          (last, 0), (last, 1), (last, 2), (0, last - 1), (0, last), (1, last), (2, last),
          (3, last),
        ])
      }
      if row == size - 2, column == 0, size % 4 != 0 {
        place([
          (last - 2, 0), (last - 1, 0), (last, 0), (0, last - 3), (0, last - 2), (0, last - 1),
          (0, last), (1, last),
        ])
      }
      // The two remaining corner cases of the standard arise only in rectangular symbols.
      repeat {
        if row < size, column >= 0, modules[row][column] == nil { placeUtah(row, column) }
        row -= 2
        column += 2
      } while row >= 0 && column < size
      row += 1
      column += 3
      repeat {
        if row >= 0, column < size, modules[row][column] == nil { placeUtah(row, column) }
        row += 2
        column -= 2
      } while row < size && column >= 0
      row += 3
      column += 1
    } while row < size || column < size
    if modules[last][last] == nil {
      modules[last][last] = true
      modules[last - 1][last - 1] = true
    }
    return modules.map { $0.map { $0 ?? false } }
  }

  private static let pad = 129
  // The ECI codeword and assignment 26.
  private static let utf8Designator = [241, 27]

  // Readers disagree on how 144x144 interleaves its check codewords, so 132x132 is the largest.
  private static let sizes = [
    (3, 5, 8, 1, 1), (5, 7, 10, 1, 1), (8, 10, 12, 1, 1), (12, 12, 14, 1, 1), (18, 14, 16, 1, 1),
    (22, 18, 18, 1, 1), (30, 20, 20, 1, 1), (36, 24, 22, 1, 1), (44, 28, 24, 1, 1),
    (62, 36, 14, 2, 1), (86, 42, 16, 2, 1), (114, 48, 18, 2, 1), (144, 56, 20, 2, 1),
    (174, 68, 22, 2, 1), (204, 84, 24, 2, 2), (280, 112, 14, 4, 2), (368, 144, 16, 4, 4),
    (456, 192, 18, 4, 4), (576, 224, 20, 4, 4), (696, 272, 22, 4, 4), (816, 336, 24, 4, 6),
    (1050, 408, 18, 6, 6), (1304, 496, 20, 6, 8),
  ].map {
    Size(
      dataCount: $0.0, checkCount: $0.1, regionSize: $0.2, regionsPerSide: $0.3, blockCount: $0.4)
  }
}
