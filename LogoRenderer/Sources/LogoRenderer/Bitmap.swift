// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// An sRGB image in memory.
public struct Bitmap: Hashable, Sendable {
  /// Rows of red, green, blue and alpha, eight bits each, with the colors premultiplied.
  public let pixels: [UInt8]
  public let width: Int
  public let height: Int

  public init(premultiplied pixels: [UInt8], width: Int, height: Int) {
    precondition(pixels.count == width * height * 4, "A pixel has four bytes")
    self.pixels = pixels
    self.width = width
    self.height = height
  }

  /// The smallest part that holds everything visible, or itself when nothing is.
  public func trimmed() -> Self {
    func isVisible(_ x: Int, _ y: Int) -> Bool { pixels[(y * width + x) * 4 + 3] > 0 }
    let rows = (0..<height).filter { y in (0..<width).contains { isVisible($0, y) } }
    let columns = (0..<width).filter { x in (0..<height).contains { isVisible(x, $0) } }
    guard let top = rows.first, let bottom = rows.last, let left = columns.first,
      let right = columns.last
    else { return self }
    let cropped = (top...bottom).flatMap { y in
      pixels[(y * width + left) * 4..<(y * width + right + 1) * 4]
    }
    return Self(premultiplied: cropped, width: right - left + 1, height: bottom - top + 1)
  }
}
