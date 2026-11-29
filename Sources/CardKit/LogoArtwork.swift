// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Cards
import LogoRenderer
import UIKit

/// A logo with the PNGs of it that the app shows.
public struct LogoArtwork: Identifiable, Sendable {
  public let id = UUID()
  public private(set) var shades: [RGBColor] = []
  public private(set) var choices: [RGBColor: Data] = [:]
  private let logo: Logo

  public var colors: [RGBColor] { logo.colors }

  private nonisolated init?(_ data: Data) {
    guard let image = UIImage(data: data), let full = image.cgImage.flatMap({ Bitmap($0) }),
      // Twice the size at which any card shows a logo.
      let small = image.resized(longestEdge: 256).cgImage.flatMap({ Bitmap($0) })
    else { return nil }
    logo = Logo(full, drawnFrom: small)
  }

  /// The artwork with its logo already drawn on the colors that a person chooses from.
  @concurrent public nonisolated static func load(_ data: Data) async -> LogoArtwork? {
    guard var artwork = LogoArtwork(data) else { return nil }
    artwork.shades = artwork.logo.shades()
    artwork.choices = await withTaskGroup { [artwork] group in
      for color in artwork.colors + artwork.shades + [.black, .white] {
        group.addTask { (color, await artwork.image(on: color)) }
      }
      return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
    }
    return artwork
  }

  @concurrent public nonisolated static func drawing(
    _ data: Data?, on color: RGBColor
  ) async -> Data? {
    data.flatMap { LogoArtwork($0) }?.png(on: color)
  }

  /// Nil when cancelled before it is drawn.
  @concurrent public nonisolated func image(on color: RGBColor) async -> Data? {
    Task.isCancelled ? nil : png(on: color)
  }

  /// Without an empty margin, so that the logo has its full size on every color.
  private nonisolated func png(on color: RGBColor) -> Data? {
    logo.image(on: color).trimmed().cgImage.flatMap { UIImage(cgImage: $0).pngData() }
  }
}
