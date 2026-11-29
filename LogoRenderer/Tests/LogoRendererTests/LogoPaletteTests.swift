// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import LogoRenderer
import Testing

struct LogoPaletteTests {
  private let red = RGBColor(hex: 0xC8102E)
  private let blue = RGBColor(hex: 0x1F4E9C)

  private func palette(
    width: Int = 40, height: Int = 40, _ pixel: (Int, Int) -> RGBColor?
  ) -> [RGBColor] {
    var bytes: [UInt8] = []
    for y in 0..<height {
      for x in 0..<width {
        let color = pixel(x, y)
        bytes += [color?.red ?? 0, color?.green ?? 0, color?.blue ?? 0, color == nil ? 0 : 255]
      }
    }
    return Logo(Bitmap(premultiplied: bytes, width: width, height: height)).colors
  }

  @Test func `offers every color of a flat logo`() {
    #expect(Set(palette { x, _ in x < 20 ? red : blue }) == [red, blue])
  }

  @Test func `leaves out blended edges`() {
    let blend = RGBColor(hex: 0x742F65)
    let colors = palette { x, _ in x < 19 ? red : x < 21 ? blend : blue }
    #expect(!colors.contains(blend))
  }

  @Test func `offers only pixel values in noisy and gradient logos`() {
    var present: Set<RGBColor> = []
    let colors = palette { x, y in
      let color = RGBColor(
        red: UInt8(200 + (x * 7 + y * 3) % 5), green: UInt8(x * 4), blue: UInt8(40 + y % 3))
      present.insert(color)
      return color
    }
    #expect(!colors.isEmpty)
    #expect(Set(colors).isSubset(of: present))
  }

  @Test func `offers the middle of a narrow gradient`() throws {
    let colors = palette { _, y in RGBColor(red: UInt8(190 + y / 2), green: 16, blue: 46) }
    #expect(colors.count == 1)
    #expect((194...206).contains(try #require(colors.first).red))
  }

  @Test func `offers a flat mark and a few shades of the gradient behind it`() {
    // A white mark on a dark to light blue gradient.
    let colors = palette(width: 60, height: 256) { x, y in
      if (20..<40).contains(x) && (80..<176).contains(y) { return .white }
      return RGBColor(
        red: UInt8(17 + y * 2 / 256), green: UInt8(29 + y * 106 / 256),
        blue: UInt8(46 + y * 138 / 256))
    }
    #expect(colors.contains(.white))
    #expect((3...4).contains(colors.count))
    #expect(colors.first != .white)
  }

  @Test func `offers several colors of a wide gradient`() {
    let colors = palette(width: 256) { x, _ in
      RGBColor(red: UInt8(255 - x), green: 40, blue: UInt8(x))
    }
    #expect(colors.count > 2)
    #expect(colors.allSatisfy { $0.green == 40 && Int($0.red) + Int($0.blue) == 255 })
  }

  @Test func `finds a plain color beside a gradient`() {
    let colors = palette(width: 120) { x, _ in
      x < 30 ? blue : RGBColor(red: 255, green: UInt8(x), blue: 0)
    }
    #expect(colors.contains(blue))
  }

  @Test func `offers the most common of nearly identical colors`() {
    let near = RGBColor(hex: 0xC9112F)
    #expect(palette { x, y in (x + y) % 5 == 0 ? near : red }.first == red)
  }

  @Test func `prefers brand colors to neutrals`() {
    #expect(palette { x, _ in x < 30 ? .white : red }.first == red)
  }

  @Test func `puts a color that hides the logo last`() {
    // The missing corner keeps the red from being a plate.
    let colors = palette(width: 100) { x, y in
      x < 50 && y < 20 ? nil : x < 97 ? red : .white
    }
    #expect(colors == [.white, red])
  }

  @Test(arguments: [0xFFFFFF, 0x000000, 0x808080, 0xC8102E, 0xFFD500, 0x0000FF] as [UInt32])
  func `offers a shade that a one-color logo stands out on`(hex: UInt32) throws {
    let color = RGBColor(hex: hex)
    let pixel = [color.red, color.green, color.blue, 255]
    let pixels = Array(repeating: pixel, count: 1600).flatMap(\.self)
    let logo = Logo(Bitmap(premultiplied: pixels, width: 40, height: 40))
    #expect(logo.colors == [color])
    #expect(logo.shades().contains { $0.contrast(with: color) >= 3 })
  }

  @Test func `offers the color of a plate first`() {
    #expect(
      palette { x, y in (14..<26).contains(x) && (14..<26).contains(y) ? red : .white }
        == [.white, red])
  }

  @Test func `reads logos drawn with hairlines`() {
    #expect(palette { x, _ in x % 3 == 0 ? red : nil }.first == red)
  }

  @Test func `ignores transparent pixels`() {
    #expect(palette { _, _ in nil } == [])
  }
}
