// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Cards
import ImageIO
import LogoRenderer
import UIKit

public enum LogoImage {
  /// A trimmed PNG for storage, or nil when the data is not an image.
  @concurrent public static func prepared(
    from data: Data, longestEdge: CGFloat = 512
  ) async -> Data? {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 2048,
    ]
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let decoded = CGImageSourceCreateThumbnailAtIndex(
        source, CGImageSourceGetPrimaryImageIndex(source), options as CFDictionary),
      let image = UIImage(cgImage: decoded).trimmingTransparentBorder()
    else { return nil }
    return image.resized(longestEdge: longestEdge).pngData()
  }

  /// The largest version that fits in this many bytes. It stays a PNG, which keeps the logo's
  /// transparency and which a widget can read, unlike HEIC.
  static func compact(_ data: Data, limit: Int) -> Data? {
    guard let image = UIImage(data: data) else { return nil }
    for edge in [156, 120, 96, 72, 52] as [CGFloat] {
      let candidate = image.resized(longestEdge: edge)
      for encoded in [candidate.pngData(), candidate.png(levels: 16), candidate.png(levels: 8)] {
        if let encoded, encoded.count <= limit { return encoded }
      }
    }
    return nil
  }
}

extension UIImage {
  /// With this many levels of every color and of transparency, which makes a much smaller file.
  fileprivate func png(levels: Int) -> Data? {
    guard let cgImage, let bitmap = Bitmap(cgImage) else { return nil }
    let step = 255 / Double(levels - 1)
    let nearest = { (value: Double) in (value / step).rounded() * step }
    var pixels = bitmap.pixels
    for pixel in stride(from: 0, to: pixels.count, by: 4) {
      let alpha = Double(pixels[pixel + 3])
      guard alpha > 0 else { continue }
      let newAlpha = nearest(alpha)
      for channel in pixel..<pixel + 3 {
        let color = nearest(min(255, Double(pixels[channel]) * 255 / alpha))
        pixels[channel] = UInt8((color * newAlpha / 255).rounded())
      }
      pixels[pixel + 3] = UInt8(newAlpha)
    }
    return Bitmap(premultiplied: pixels, width: bitmap.width, height: bitmap.height).cgImage
      .flatMap { UIImage(cgImage: $0).pngData() }
  }
}

extension UIImage {
  func resized(longestEdge: CGFloat) -> UIImage {
    let pixels = CGSize(width: size.width * scale, height: size.height * scale)
    let ratio = min(1, longestEdge / max(pixels.width, pixels.height))
    let target = CGSize(
      width: max(1, (pixels.width * ratio).rounded()),
      height: max(1, (pixels.height * ratio).rounded()))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = false
    format.preferredRange = .standard
    return UIGraphicsImageRenderer(size: target, format: format).image { _ in
      draw(in: CGRect(origin: .zero, size: target))
    }
  }

  func trimmingTransparentBorder() -> UIImage? {
    guard let image = cgImage else { return nil }
    let width = image.width
    let height = image.height
    var alpha = [UInt8](repeating: 0, count: width * height)
    let drawn = alpha.withUnsafeMutableBytes { buffer -> Bool in
      guard
        let context = CGContext(
          data: buffer.baseAddress, width: width, height: height,
          bitsPerComponent: 8, bytesPerRow: width,
          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        )
      else { return false }
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    guard drawn else { return self }
    var (left, right, top, bottom) = (width, -1, height, -1)
    for y in 0..<height {
      for x in 0..<width where alpha[y * width + x] > 8 {
        left = min(left, x)
        right = max(right, x)
        top = min(top, y)
        bottom = max(bottom, y)
      }
    }
    guard right >= left else { return nil }
    let bounds = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
    return image.cropping(to: bounds).map { UIImage(cgImage: $0) }
  }
}
