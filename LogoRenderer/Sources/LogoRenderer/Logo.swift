// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// A logo, the background colors that suit it, and how it looks on any background.
///
/// The original image is never changed. ``image(on:)`` returns a copy.
public struct Logo: Sendable {
  /// The logo's own colors, the best background first: that of its plate if it has one, and
  /// otherwise the one that is most colorful and common.
  public let colors: [RGBColor]
  /// The color of the sign that the logo is printed on, if it is.
  public let plate: RGBColor?

  private let palette: LogoPalette
  private let drawing: LogoDrawing

  /// - Parameters:
  ///   - image: The logo in full, which its colors are read from.
  ///   - reduced: A smaller version to draw from, when the logo is only shown small.
  public init(_ image: Bitmap, drawnFrom reduced: Bitmap? = nil) {
    palette = LogoPalette(image)
    drawing = LogoDrawing(reduced ?? image, inks: palette.colors)
    let plate = drawing.plateColor
    self.plate = plate
    colors = [plate].compactMap(\.self) + palette.colors.filter { $0 != plate }
  }

  /// Darker and lighter versions of the logo's hues, those on which it shows best first. The logo
  /// is never redrawn on them.
  public func shades() -> [RGBColor] { palette.shades(for: drawing) }

  /// Whether the logo has to be redrawn on this background.
  public func isRedrawn(on background: RGBColor) -> Bool { drawing.isRedrawn(on: background) }

  /// The logo as it looks on this background, in the size it is drawn from.
  public func image(on background: RGBColor) -> Bitmap { drawing.image(on: background) }
}
