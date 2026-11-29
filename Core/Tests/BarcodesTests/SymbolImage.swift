// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes

/// A code as black and white pixels of one byte each, surrounded by its quiet zone and a margin.
struct SymbolImage {
  let width: Int
  let height: Int
  let pixels: [UInt8]

  init(_ symbol: BarcodeSymbol, margin: Int = 0) {
    let (scale, zone) = (4, symbol.quietZone)
    let rows = symbol.kind == .linear ? 30 : symbol.height
    let (left, top) = (zone.leading + margin, zone.top + margin)
    width = (left + symbol.width + zone.trailing + margin) * scale
    height = (top + rows + zone.bottom + margin) * scale
    var pixels: [UInt8] = []
    pixels.reserveCapacity(width * height)
    for y in 0..<height {
      for x in 0..<width {
        let (column, row) = (x / scale - left, y / scale - top)
        let isDark =
          (0..<symbol.width).contains(column) && (0..<rows).contains(row)
          && symbol[column, symbol.kind == .linear ? 0 : row]
        pixels.append(isDark ? 0 : 255)
      }
    }
    self.pixels = pixels
  }
}
