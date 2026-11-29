// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-FileCopyrightText: 2013 ZXing authors
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved AND Apache-2.0
//
// The symbol layout is adapted from ZXing 3.5.3
// (core/src/main/java/com/google/zxing/aztec/encoder/Encoder.java,
// https://github.com/zxing/zxing, Apache-2.0), rewritten in Swift.

/// ISO/IEC 24778 with the recommended error correction. Text beyond ASCII is marked as UTF-8.
enum Aztec {
  private struct Layout {
    let isCompact: Bool
    let layers: Int

    var bitCount: Int { ((isCompact ? 88 : 112) + 16 * layers) * layers }

    var wordSize: Int {
      switch layers {
      case ...2: 6
      case ...8: 8
      case ...22: 10
      default: 12
      }
    }

    static let all =
      (1...4).map { Self(isCompact: true, layers: $0) }
      + (4...32).map { Self(isCompact: false, layers: $0) }
  }

  static func symbol(for value: [UInt8]) throws -> BarcodeSymbol {
    let bits = AztecText.bits(for: value)
    for layout in Layout.all where bits.count <= layout.bitCount {
      let words = stuffed(bits, wordSize: layout.wordSize)
      let capacity = layout.bitCount / layout.wordSize
      let checkCount = (capacity * 23 + 99) / 100 + 3
      if words.count + checkCount <= capacity, words.count <= (layout.isCompact ? 64 : 2048) {
        return drawn(words, layout: layout)
      }
    }
    throw BarcodeError.tooLong
  }

  /// Splits the bits into words, none of them all zeroes or all ones.
  private static func stuffed(_ bits: [Bool], wordSize: Int) -> [Int] {
    let mask = 1 << wordSize - 2
    var words: [Int] = []
    var index = 0
    while index < bits.count {
      let word = (index..<index + wordSize).reduce(0) { value, position in
        value << 1 | (position >= bits.count || bits[position] ? 1 : 0)
      }
      switch word & mask {
      case mask:
        words.append(mask)
        index += wordSize - 1
      case 0:
        words.append(1)
        index += wordSize - 1
      default:
        words.append(word)
        index += wordSize
      }
    }
    return words
  }

  private static func checkWords(for words: [Int], count: Int, wordSize: Int) -> [Int] {
    let polynomial =
      switch wordSize {
      case 4: 0x13
      case 6: 0x43
      case 8: 0x12D
      case 10: 0x409
      default: 0x1069
      }
    return ReedSolomon(
      fieldSize: 1 << wordSize, polynomial: polynomial, firstRoot: 1, checkCount: count
    ).checkWords(for: words)
  }

  private static func modeMessage(_ layout: Layout, wordCount: Int) -> [Bool] {
    var bits: [Bool] = []
    bits.append(bits: layout.layers - 1, count: layout.isCompact ? 2 : 5)
    bits.append(bits: wordCount - 1, count: layout.isCompact ? 6 : 11)
    let checks = checkWords(
      for: bits.words(of: 4), count: layout.isCompact ? 5 : 6, wordSize: 4)
    for check in checks { bits.append(bits: check, count: 4) }
    return bits
  }

  private static func drawn(_ words: [Int], layout: Layout) -> BarcodeSymbol {
    let checkCount = layout.bitCount / layout.wordSize - words.count
    var message = [Bool](repeating: false, count: layout.bitCount % layout.wordSize)
    for word in words + checkWords(for: words, count: checkCount, wordSize: layout.wordSize) {
      message.append(bits: word, count: layout.wordSize)
    }

    let baseSize = (layout.isCompact ? 11 : 14) + layout.layers * 4
    let size = layout.isCompact ? baseSize : baseSize + 1 + 2 * ((baseSize / 2 - 1) / 15)
    let center = size / 2
    // The data modules skip the reference grid, which runs every 16 modules from the center.
    let positions: [Int] =
      if layout.isCompact {
        Array(0..<size)
      } else {
        (0..<size).filter { abs($0 - center) % 16 != 0 }
      }
    var symbol = BarcodeSymbol(width: size, height: size, quietZone: .all(0))

    var start = 0
    for layer in 0..<layout.layers {
      let rowSize = (layout.layers - layer) * 4 + (layout.isCompact ? 9 : 12)
      for along in 0..<rowSize {
        for across in 0..<2 {
          let side = { message[start + rowSize * 2 * $0 + along * 2 + across] }
          let near = positions[layer * 2 + across]
          let far = positions[baseSize - 1 - layer * 2 - across]
          let forward = positions[layer * 2 + along]
          let backward = positions[baseSize - 1 - layer * 2 - along]
          symbol[near, forward] = side(0)
          symbol[forward, far] = side(1)
          symbol[far, backward] = side(2)
          symbol[backward, near] = side(3)
        }
      }
      start += rowSize * 8
    }
    if !layout.isCompact { drawReferenceGrid(on: &symbol) }
    drawFinder(radius: layout.isCompact ? 4 : 6, on: &symbol)
    drawModeMessage(
      modeMessage(layout, wordCount: words.count), isCompact: layout.isCompact, on: &symbol)
    return symbol
  }

  private static func drawReferenceGrid(on symbol: inout BarcodeSymbol) {
    let center = symbol.width / 2
    for line in stride(from: center % 16, to: symbol.width, by: 16) {
      for index in stride(from: center % 2, to: symbol.width, by: 2) {
        symbol[line, index] = true
        symbol[index, line] = true
      }
    }
  }

  private static func drawFinder(radius: Int, on symbol: inout BarcodeSymbol) {
    let center = symbol.width / 2
    let edge = radius + 1
    for y in -edge...edge {
      for x in -edge...edge {
        symbol[center + x, center + y] = max(abs(x), abs(y)).isMultiple(of: 2)
      }
    }
    for (x, y) in [
      (-edge, -edge), (1 - edge, -edge), (-edge, 1 - edge),
      (edge, -edge), (edge, 1 - edge), (edge, edge - 1),
    ] {
      symbol[center + x, center + y] = true
    }
  }

  private static func drawModeMessage(
    _ message: [Bool], isCompact: Bool, on symbol: inout BarcodeSymbol
  ) {
    let center = symbol.width / 2
    let edge = isCompact ? 5 : 7
    let sideLength = isCompact ? 7 : 10
    for index in 0..<sideLength {
      let offset = center - sideLength / 2 + index + (isCompact ? 0 : index / 5)
      symbol[offset, center - edge] = message[index]
      symbol[center + edge, offset] = message[sideLength + index]
      symbol[offset, center + edge] = message[sideLength * 3 - 1 - index]
      symbol[center - edge, offset] = message[sideLength * 4 - 1 - index]
    }
  }
}
