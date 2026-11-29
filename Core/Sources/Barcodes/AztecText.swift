// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// The shortest bit sequence for a value in the character modes of ISO/IEC 24778.
enum AztecText {
  private enum Mode: Int, CaseIterable {
    case upper, lower, mixed, punctuation, digit

    var codeSize: Int { self == .digit ? 4 : 5 }
    var hasBinaryShift: Bool { self == .upper || self == .lower || self == .mixed }

    var latches: [(code: Int, mode: Mode)] {
      switch self {
      case .upper: [(28, .lower), (29, .mixed), (30, .digit)]
      case .lower: [(29, .mixed), (30, .digit)]
      case .mixed: [(28, .lower), (29, .upper), (30, .punctuation)]
      case .punctuation: [(31, .upper)]
      case .digit: [(14, .upper)]
      }
    }

    var shifts: [(code: Int, mode: Mode)] {
      switch self {
      case .upper, .mixed: [(0, .punctuation)]
      case .lower: [(0, .punctuation), (28, .upper)]
      case .punctuation: []
      case .digit: [(0, .punctuation), (15, .upper)]
      }
    }

    func code(for byte: UInt8) -> Int? {
      switch self {
      case .upper:
        byte == 32 ? 1 : (65...90).contains(byte) ? Int(byte) - 63 : nil
      case .lower:
        byte == 32 ? 1 : (97...122).contains(byte) ? Int(byte) - 95 : nil
      case .mixed:
        Self.mixedCharacters.firstIndex(of: byte).map { $0 + 1 }
      case .punctuation:
        byte == 13 ? 1 : Self.punctuationCharacters.firstIndex(of: byte).map { $0 + 6 }
      case .digit:
        switch byte {
        case 32: 1
        case 44: 12
        case 46: 13
        default: byte.isDigit ? byte.digit + 2 : nil
        }
      }
    }

    private static let mixedCharacters: [UInt8] =
      [32] + Array(1...13) + Array(27...31) + Array("@\\^_`|~".utf8) + [127]
    private static let punctuationCharacters = Array("!\"#$%&'()*+,-./:;<=>?[]{}".utf8)
  }

  /// A step of an encoding: a code, or a binary shift over the bytes before its end.
  private struct Step {
    enum Content {
      case code(Int, size: Int)
      case binary(Range<Int>)
    }

    let previous: Int?
    let content: Content
  }

  private struct Path {
    var cost = Int.max / 2
    var step: Int?
  }

  static func bits(for value: [UInt8]) -> [Bool] {
    var steps: [Step] = []
    func extend(_ path: Path, with content: Step.Content, cost: Int) -> Path {
      steps.append(Step(previous: path.step, content: content))
      return Path(cost: path.cost + cost, step: steps.count - 1)
    }
    func extend(_ path: Path, code: Int, in mode: Mode) -> Path {
      extend(path, with: .code(code, size: mode.codeSize), cost: mode.codeSize)
    }

    let modeCount = Mode.allCases.count
    var paths = Array(
      repeating: [Path](repeating: Path(), count: modeCount), count: value.count + 1)
    paths[0][Mode.upper.rawValue] = Path(cost: 0, step: nil)
    // The cheapest long binary shift into each mode, by its start and its cost so far.
    var longStarts = [Int?](repeating: nil, count: modeCount)

    for index in 0...value.count {
      for mode in Mode.allCases where mode.hasBinaryShift && index > 0 {
        let candidates =
          Array(max(0, index - longestShortRun)..<index)
          + [longStarts[mode.rawValue]].compactMap { $0 }
        for start in candidates {
          let cost = binaryCost(index - start)
          if paths[start][mode.rawValue].cost + cost < paths[index][mode.rawValue].cost {
            paths[index][mode.rawValue] = extend(
              paths[start][mode.rawValue], with: .binary(start..<index), cost: cost)
          }
        }
      }
      // No mode is more than four latches from another.
      for _ in 0..<4 {
        for mode in Mode.allCases {
          let path = paths[index][mode.rawValue]
          for latch in mode.latches
          where path.cost + mode.codeSize < paths[index][latch.mode.rawValue].cost {
            paths[index][latch.mode.rawValue] = extend(path, code: latch.code, in: mode)
          }
        }
      }
      for mode in Mode.allCases where index >= longestShortRun {
        let start = index - longestShortRun
        let candidate = paths[start][mode.rawValue].cost - start * 8
        if longStarts[mode.rawValue].map({ paths[$0][mode.rawValue].cost - $0 * 8 > candidate })
          ?? true
        {
          longStarts[mode.rawValue] = start
        }
      }
      guard index < value.count else { break }

      for mode in Mode.allCases {
        let path = paths[index][mode.rawValue]
        func advance(by count: Int, code: Int, shift: (code: Int, mode: Mode)?) {
          let size = shift.map { mode.codeSize + $0.mode.codeSize } ?? mode.codeSize
          guard path.cost + size < paths[index + count][mode.rawValue].cost else { return }
          let shifted = shift.map { extend(path, code: $0.code, in: mode) } ?? path
          paths[index + count][mode.rawValue] = extend(
            shifted, code: code, in: shift?.mode ?? mode)
        }
        for target in [(code: 0, mode: mode)] + mode.shifts {
          let shift = target.mode == mode ? nil : target
          if let code = target.mode.code(for: value[index]) {
            advance(by: 1, code: code, shift: shift)
          }
          if target.mode == .punctuation, index + 1 < value.count,
            let code = pairs[Array(value[index...index + 1])]
          {
            advance(by: 2, code: code, shift: shift)
          }
        }
      }
    }

    var bits: [Bool] = []
    if value.contains(where: { $0 >= 128 }) { bits.append(pattern: utf8Designator) }
    var contents: [Step.Content] = []
    var next = paths[value.count].min { $0.cost < $1.cost }!.step
    while let index = next {
      contents.append(steps[index].content)
      next = steps[index].previous
    }
    for content in contents.reversed() {
      switch content {
      case .code(let code, let size):
        bits.append(bits: code, count: size)
      case .binary(let range):
        bits.append(bits: 31, count: 5)
        if range.count <= longestShortRun {
          bits.append(bits: range.count, count: 5)
        } else {
          bits.append(bits: 0, count: 5)
          bits.append(bits: range.count - longestShortRun, count: 11)
        }
        for byte in value[range] { bits.append(bits: Int(byte), count: 8) }
      }
    }
    return bits
  }

  private static func binaryCost(_ count: Int) -> Int {
    count * 8 + (count <= longestShortRun ? 10 : 21)
  }

  private static let longestShortRun = 31
  private static let pairs: [[UInt8]: Int] = [
    Array("\r\n".utf8): 2, Array(". ".utf8): 3, Array(", ".utf8): 4, Array(": ".utf8): 5,
  ]
  // A shift to punctuation, FLG(2), and the digits of ECI assignment 26.
  private static let utf8Designator = "0000000000" + "010" + "0100" + "1000"
}
