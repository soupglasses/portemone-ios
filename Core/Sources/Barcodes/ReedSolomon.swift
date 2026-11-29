// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// Reed-Solomon check words over GF(2^n).
struct ReedSolomon {
  private let exponents: [Int]
  private let logarithms: [Int]
  private let generator: [Int]

  /// The generator polynomial has the roots a^firstRoot, a^(firstRoot + 1), and so on.
  init(fieldSize: Int, polynomial: Int, firstRoot: Int, checkCount: Int) {
    let order = fieldSize - 1
    var exponents = Array(repeating: 1, count: order * 2)
    var logarithms = Array(repeating: 0, count: fieldSize)
    var value = 1
    for power in 0..<order {
      exponents[power] = value
      exponents[power + order] = value
      logarithms[value] = power
      value <<= 1
      if value >= fieldSize { value ^= polynomial }
    }
    var generator = [1]
    for root in firstRoot..<firstRoot + checkCount {
      var product = generator + [0]
      for (index, coefficient) in generator.enumerated() where coefficient != 0 {
        product[index + 1] ^= exponents[logarithms[coefficient] + root % order]
      }
      generator = product
    }
    self.exponents = exponents
    self.logarithms = logarithms
    self.generator = generator
  }

  func checkWords(for data: some Sequence<Int>) -> [Int] {
    let count = generator.count - 1
    var remainder = Array(repeating: 0, count: count)
    for word in data {
      let factor = word ^ remainder[0]
      remainder.removeFirst()
      remainder.append(0)
      guard factor != 0 else { continue }
      for index in 0..<count where generator[index + 1] != 0 {
        remainder[index] ^= exponents[logarithms[factor] + logarithms[generator[index + 1]]]
      }
    }
    return remainder
  }
}
