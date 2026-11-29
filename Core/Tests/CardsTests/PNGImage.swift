// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Foundation

@testable import Cards

/// Reads the 8-bit RGBA PNGs the app ships, which Foundation cannot decode on Linux.
struct PNGImage {
  struct Unsupported: Error {}

  let width: Int
  let height: Int
  let pixels: [UInt8]

  var premultiplied: [UInt8] {
    pixels.indices.map { index in
      index % 4 == 3
        ? pixels[index] : UInt8(Int(pixels[index]) * Int(pixels[index | 3]) / 255)
    }
  }

  init(logo name: String) throws {
    let repository = URL(filePath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent()
    let file = repository.appending(path: "Sources/Portemone/Resources/\(name).png")
    try self.init([UInt8](Data(contentsOf: file)))
  }

  private init(_ bytes: [UInt8]) throws {
    func long(_ offset: Int) -> Int { bytes[offset..<offset + 4].reduce(0) { $0 << 8 | Int($1) } }
    // Eight bits, RGBA, not interlaced.
    guard Array(bytes[24..<29]) == [8, 6, 0, 0, 0] else { throw Unsupported() }
    width = long(16)
    height = long(20)
    var compressed: [UInt8] = []
    var offset = 8
    while offset < bytes.count {
      let length = long(offset)
      if bytes[offset + 4..<offset + 8].elementsEqual("IDAT".utf8) {
        compressed += bytes[offset + 8..<offset + 8 + length]
      }
      offset += length + 12
    }
    let stride = width * 4
    // Without zlib's header and checksum.
    var inflater = Inflater(
      input: compressed.dropFirst(2).dropLast(4), size: (stride + 1) * height)
    let rows = try inflater.inflate()
    var pixels: [UInt8] = []
    for row in 0..<height {
      let filter = rows[row * (stride + 1)]
      for column in 0..<stride {
        let raw = rows[row * (stride + 1) + 1 + column]
        let left = column < 4 ? 0 : Int(pixels[row * stride + column - 4])
        let up = row == 0 ? 0 : Int(pixels[(row - 1) * stride + column])
        let corner = row == 0 || column < 4 ? 0 : Int(pixels[(row - 1) * stride + column - 4])
        let prediction =
          switch filter {
          case 0: 0
          case 1: left
          case 2: up
          case 3: (left + up) / 2
          case 4:
            [left, up, corner].min { abs(left + up - corner - $0) < abs(left + up - corner - $1) }!
          default: throw Unsupported()
          }
        pixels.append(raw &+ UInt8(prediction))
      }
    }
    self.pixels = pixels
  }
}
