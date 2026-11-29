// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

extension UInt8 {
  var isDigit: Bool { (0x30...0x39).contains(self) }
  var digit: Int { Int(self) - 0x30 }
}

extension Collection<UInt8> {
  /// The number these ASCII digits spell.
  var number: Int { reduce(0) { $0 * 10 + $1.digit } }
}

extension [Bool] {
  mutating func append(bits value: Int, count: Int) {
    for bit in stride(from: count - 1, through: 0, by: -1) {
      append(value >> bit & 1 == 1)
    }
  }

  mutating func append(pattern: String) {
    append(contentsOf: pattern.utf8.map { $0 == UInt8(ascii: "1") })
  }

  /// Appends alternating bars and spaces, bar first.
  mutating func append(widths: some Sequence<Int>) {
    for (index, width) in widths.enumerated() {
      append(contentsOf: repeatElement(index.isMultiple(of: 2), count: width))
    }
  }

  /// Appends alternating bars and spaces, where a set bit makes the element wide.
  mutating func append(wideElements: Int, of count: Int) {
    append(
      widths: (0..<count).map { wideElements >> (count - 1 - $0) & 1 == 1 ? wideElementWidth : 1 })
  }

  /// Splits the bits into words of one size, leading bit first.
  func words(of size: Int) -> [Int] {
    stride(from: 0, to: count, by: size).map { start in
      self[start..<start + size].reduce(0) { $0 << 1 | ($1 ? 1 : 0) }
    }
  }
}

// The widest ratio the two-width symbologies allow, and always above the 2.2 that narrow
// elements under 0.5 mm need.
let wideElementWidth = 3
