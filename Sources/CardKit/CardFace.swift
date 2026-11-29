// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes
import Cards
import SwiftUI

/// The card as the Lock Screen shows it. The app draws its cards with the same view.
public struct CardFace: View {
  public static let height: CGFloat = 160
  static let margin: CGFloat = 14

  private let content: FaceContent
  private let background: Color
  private let foreground: Color

  private let cornerRadius: CGFloat
  private let invalid: LocalizedStringResource

  /// The system rounds the Lock Screen's corners. Elsewhere the face rounds its own.
  public init(
    _ content: FaceContent, cornerRadius: CGFloat = 0,
    invalid: LocalizedStringResource = "Open card to scan"
  ) {
    self.invalid = invalid
    self.content = content
    background = Color(content.background)
    foreground = Color(content.foreground)
    self.cornerRadius = cornerRadius
  }

  public var body: some View {
    if cornerRadius > 0 {
      let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
      face.background(background, in: shape).containerShape(shape)
    } else {
      face.background(background)
    }
  }

  /// The code's white plate has the corners of what it is in: the card, or the Lock Screen's own
  /// shape.
  private var face: some View {
    Group {
      switch content.format {
      case .none: plain
      case let format where format.isSquare: square
      default: wide
      }
    }
    .frame(height: Self.height)
    .frame(maxWidth: .infinity)
  }

  private var plain: some View {
    VStack(alignment: .leading, spacing: 12) {
      LogoView(data: content.logo, size: 52)
      title(lines: 2)
      if !content.value.isEmpty { number }
    }
    .padding(Self.margin)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }

  private var square: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 12) {
        LogoView(data: content.logo, size: 52)
        VStack(alignment: .leading, spacing: 2) {
          title(lines: 2)
          number
        }
      }
      .padding(.horizontal, Self.margin)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      // The full quiet zone, as the plate's round corners cut into a narrower one at the code's own
      // corners, where a scanner looks for it.
      BarcodeView(content.value, format: content.format, quietModules: 4, invalid: invalid)
        .frame(width: 150, height: 150)
        .frame(width: Self.height, height: Self.height)
        .background(.white, in: ContainerRelativeShape())
    }
  }

  private var wide: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        LogoView(data: content.logo, size: 34)
        title(lines: 2)
        Spacer(minLength: 0)
        number.layoutPriority(1)
      }
      .frame(height: 34)
      .padding(Self.margin)
      BarcodeView(content.value, format: content.format, invalid: invalid)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white, in: ContainerRelativeShape())
    }
  }

  private func title(lines: Int) -> some View {
    Text(content.name)
      .font(.system(size: 20, weight: .semibold))
      .foregroundStyle(foreground)
      .lineLimit(lines)
      .minimumScaleFactor(0.65)
  }

  private var number: some View {
    Text(content.value)
      .font(.system(size: 15, weight: .medium).monospacedDigit())
      .foregroundStyle(foreground.opacity(0.85))
      .lineLimit(1)
      .truncationMode(.middle)
      .minimumScaleFactor(0.75)
  }
}

public struct LogoView: View {
  private let data: Data?
  private let size: CGFloat
  private let maxWidth: CGFloat

  /// A wide logo is drawn wider than `size`, up to `maxWidth`.
  public init(data: Data?, size: CGFloat, maxWidth: CGFloat = .infinity) {
    self.data = data
    self.size = size
    self.maxWidth = maxWidth
  }

  /// Scrolling shows the same few logos again and again.
  private static let decoded = NSCache<NSData, UIImage>()

  private var image: UIImage? {
    guard let data else { return nil }
    if let image = Self.decoded.object(forKey: data as NSData) { return image }
    guard let image = UIImage(data: data) else { return nil }
    let prepared = image.preparingForDisplay() ?? image
    Self.decoded.setObject(prepared, forKey: data as NSData)
    return prepared
  }

  public var body: some View {
    if let image {
      // Wide logos get lower, so that every logo looks about as large as a square one.
      let aspect = image.size.width / max(image.size.height, 1)
      let width =
        aspect > 1 ? min(size * aspect.squareRoot(), size * 1.6, maxWidth) : size * aspect
      Image(uiImage: image)
        .resizable()
        .renderingMode(.original)
        .frame(width: width, height: width / aspect)
        .accessibilityHidden(true)
    }
  }
}

extension Color {
  public init(_ color: RGBColor) {
    self.init(
      .sRGB, red: Double(color.red) / 255, green: Double(color.green) / 255,
      blue: Double(color.blue) / 255)
  }
}

extension BarcodeFormat {
  public var isSquare: Bool { self == .qrCode || self == .aztec || self == .dataMatrix }
}
