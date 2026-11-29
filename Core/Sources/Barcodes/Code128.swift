// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// ISO/IEC 15417, in the fewest symbol characters that code set latches allow.
enum Code128 {
  private enum CodeSet: Int, CaseIterable {
    case b, c, a

    var start: Int {
      switch self {
      case .a: 103
      case .b: 104
      case .c: 105
      }
    }

    var latch: Int {
      switch self {
      case .a: 101
      case .b: 100
      case .c: 99
      }
    }

    var characters: Int { self == .c ? 2 : 1 }

    func character(for value: [UInt8], at index: Int) -> Int? {
      let byte = Int(value[index])
      switch self {
      case .a: return byte < 96 ? (byte + 64) % 96 : nil
      case .b: return byte >= 32 ? byte - 32 : nil
      case .c:
        guard index + 1 < value.count, value[index].isDigit, value[index + 1].isDigit else {
          return nil
        }
        return value[index...index + 1].number
      }
    }
  }

  static func symbol(for value: [UInt8]) throws -> BarcodeSymbol {
    guard value.allSatisfy({ $0 < 128 }) else { throw BarcodeError.unsupportedCharacters }
    var characters = characters(for: value)
    let check = characters.enumerated().reduce(0) { sum, next in
      sum + next.element * max(next.offset, 1)
    }
    characters += [check % 103, stop]
    var modules: [Bool] = []
    for character in characters {
      modules.append(widths: patterns[character].utf8.lazy.map(\.digit))
    }
    return BarcodeSymbol(linear: modules, quietZone: .sides(10, 10))
  }

  private static func characters(for value: [UInt8]) -> [Int] {
    let unreachable = value.count * 2 + 1
    var costs = Array(
      repeating: CodeSet.allCases.map { _ in 0 }, count: value.count + 1)
    var directCosts = costs
    for index in value.indices.reversed() {
      for set in CodeSet.allCases {
        directCosts[index][set.rawValue] =
          set.character(for: value, at: index) == nil
          ? unreachable : 1 + costs[index + set.characters][set.rawValue]
      }
      let cheapest = directCosts[index].min()!
      costs[index] = directCosts[index].map { min($0, cheapest + 1) }
    }

    func cheapestSet(at index: Int) -> CodeSet {
      CodeSet.allCases.min { directCosts[index][$0.rawValue] < directCosts[index][$1.rawValue] }!
    }
    var set = cheapestSet(at: 0)
    var characters = [set.start]
    var index = 0
    while index < value.count {
      if directCosts[index][set.rawValue] > costs[index][set.rawValue] {
        set = cheapestSet(at: index)
        characters.append(set.latch)
      }
      characters.append(set.character(for: value, at: index)!)
      index += set.characters
    }
    return characters
  }

  private static let stop = 106
  private static let patterns = [
    "212222", "222122", "222221", "121223", "121322", "131222", "122213", "122312", "132212",
    "221213", "221312", "231212", "112232", "122132", "122231", "113222", "123122", "123221",
    "223211", "221132", "221231", "213212", "223112", "312131", "311222", "321122", "321221",
    "312212", "322112", "322211", "212123", "212321", "232121", "111323", "131123", "131321",
    "112313", "132113", "132311", "211313", "231113", "231311", "112133", "112331", "132131",
    "113123", "113321", "133121", "313121", "211331", "231131", "213113", "213311", "213131",
    "311123", "311321", "331121", "312113", "312311", "332111", "314111", "221411", "431111",
    "111224", "111422", "121124", "121421", "141122", "141221", "112214", "112412", "122114",
    "122411", "142112", "142211", "241211", "221114", "413111", "241112", "134111", "111242",
    "121142", "121241", "114212", "124112", "124211", "411212", "421112", "421211", "212141",
    "214121", "412121", "111143", "111341", "131141", "114113", "114311", "411113", "411311",
    "113141", "114131", "311141", "411131", "211412", "211214", "211232", "2331112",
  ]
}
