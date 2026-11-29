// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// The modules of a code without its quiet zone. A linear code is one row, drawn to any height.
public struct BarcodeSymbol: Hashable, Sendable {
  public enum Kind: Hashable, Sendable {
    case linear
    case matrix
  }

  /// The light modules a code needs on each side.
  public struct QuietZone: Hashable, Sendable {
    public let leading: Int
    public let trailing: Int
    public let top: Int
    public let bottom: Int

    static func sides(_ leading: Int, _ trailing: Int) -> Self {
      Self(leading: leading, trailing: trailing, top: 0, bottom: 0)
    }

    static func all(_ size: Int) -> Self {
      Self(leading: size, trailing: size, top: size, bottom: size)
    }
  }

  public let kind: Kind
  public let width: Int
  public let height: Int
  public let quietZone: QuietZone
  private var modules: [Bool]

  /// Whether the module is dark.
  public internal(set) subscript(column: Int, row: Int) -> Bool {
    get {
      precondition((0..<width).contains(column) && (0..<height).contains(row))
      return modules[row * width + column]
    }
    set {
      precondition((0..<width).contains(column) && (0..<height).contains(row))
      modules[row * width + column] = newValue
    }
  }

  init(linear modules: [Bool], quietZone: QuietZone) {
    kind = .linear
    width = modules.count
    height = 1
    self.quietZone = quietZone
    self.modules = modules
  }

  init(width: Int, height: Int, quietZone: QuietZone) {
    kind = .matrix
    self.width = width
    self.height = height
    self.quietZone = quietZone
    modules = Array(repeating: false, count: width * height)
  }
}
