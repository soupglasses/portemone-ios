// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
#if canImport(CoreGraphics)
  import CoreGraphics

  extension Bitmap {
    public init?(_ image: CGImage) {
      let (width, height) = (image.width, image.height)
      var pixels = [UInt8](repeating: 0, count: width * height * 4)
      let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = Self.context(buffer, width: width, height: height) else { return false }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return true
      }
      guard drawn else { return nil }
      self.init(premultiplied: pixels, width: width, height: height)
    }

    public var cgImage: CGImage? {
      var pixels = pixels
      return pixels.withUnsafeMutableBytes {
        Self.context($0, width: width, height: height)?.makeImage()
      }
    }

    private static func context(
      _ buffer: UnsafeMutableRawBufferPointer, width: Int, height: Int
    ) -> CGContext? {
      CGColorSpace(name: CGColorSpace.sRGB).flatMap {
        CGContext(
          data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width * 4, space: $0,
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      }
    }
  }
#endif
