// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import LogoRenderer
import Testing

/// The logos the app ships, as it draws them.
struct DemoLogoTests {
  private static let logos = Dictionary(
    uniqueKeysWithValues: (flat.keys + ["gem-og-glem"]).map { name in
      let logo = Task {
        let image = try PNGImage(logo: name)
        return Logo(
          Bitmap(premultiplied: image.premultiplied, width: image.width, height: image.height))
      }
      return (name, logo)
    })

  private func logo(_ name: String) async throws -> Logo {
    try await #require(Self.logos[name]).value
  }

  private static let flat: [String: Set<UInt32>] = [
    "brutto-minus": [0x652A7C, 0xFFF4D9, 0xFF856E],
    "flatpack-family": [0xD3122E, 0x00287A, 0xFFFFFF],
    "laast-cykler": [0xFFC93C, 0x0B4F47],
    "blankas": [0xC2185B, 0xF4B3C6],
    "tudsen": [0x3D2314, 0x2CC4B4],
  ]

  @Test(arguments: flat)
  func `flat logos offer exactly their own colors`(logo: String, colors: Set<UInt32>) async throws {
    #expect(Set(try await self.logo(logo).colors) == Set(colors.map { RGBColor(hex: $0) }))
  }

  private func shades(_ name: String) async throws -> [RGBColor] { try await logo(name).shades() }

  /// The colors of the logo as drawn on a card, or nil when it stays as it is.
  private func inks(_ name: String, on background: UInt32) async throws -> Set<UInt32>? {
    let logo = try await logo(name)
    guard logo.isRedrawn(on: RGBColor(hex: background)) else { return nil }
    return Set(Logo(logo.image(on: RGBColor(hex: background))).colors.map(\.hex))
  }

  @Test func `a one-color logo is drawn like text on its own color`() async throws {
    let orange = RGBColor(hex: 0xF58A3C)
    #expect(try await logo("gem-og-glem").colors == [orange])
    #expect(try await inks("gem-og-glem", on: 0xF58A3C) == [orange.readableForeground.hex])
  }

  @Test func `a padlock on its own green turns white around a letter in the card's color`()
    async throws
  {
    #expect(try await inks("laast-cykler", on: 0x0B4F47) == [0xFFFFFF])
  }

  @Test func `a toad on its own brown turns white around a face in the card's color`() async throws
  {
    #expect(try await inks("tudsen", on: 0x3D2314) == [0xFFFFFF])
  }

  @Test func `a dark sign loses its plate on black`() async throws {
    #expect(try await inks("flatpack-family", on: 0x000000) == [0xFFFFFF, 0xD3122E])
  }

  @Test(
    arguments: [
      "flatpack-family": 0x00287A, "brutto-minus": nil, "blankas": nil, "tudsen": nil,
    ] as [String: UInt32?])
  func `only a sign has a plate`(logo: String, plate: UInt32?) async throws {
    #expect(try await self.logo(logo).plate?.hex == plate)
  }

  @Test func `a sign offers the color of its plate first`() async throws {
    #expect(try await logo("flatpack-family").colors.first == RGBColor(hex: 0x00287A))
  }

  @Test(arguments: flat.keys + ["gem-og-glem"])
  func `every outline is readable on every card`(logo: String) async throws {
    let logo = try await self.logo(logo)
    for card in logo.colors + [.black, .white] {
      let contrasts = outline(of: logo.image(on: card)).map { $0.contrast(with: card) }
      let readable = contrasts.count { $0 >= 1.6 }
      // Some pixels are where an outline meets a hole, or its corner is blended.
      #expect(readable * 10 >= contrasts.count * 9, "\(card): \(readable) of \(contrasts.count)")
    }
  }

  /// The colors of the opaque pixels that are first met from each side.
  private func outline(of image: Bitmap) -> [RGBColor] {
    let (pixels, width) = (image.pixels, image.width)
    let lastRow = (image.height - 1) * width
    let rows = stride(from: 0, through: lastRow, by: width).flatMap { start in
      let end = start + width - 1
      return [stride(from: start, through: end, by: 1), stride(from: end, through: start, by: -1)]
    }
    let columns = (0..<width).flatMap { top in
      let bottom = top + lastRow
      return [
        stride(from: top, through: bottom, by: width),
        stride(from: bottom, through: top, by: -width),
      ]
    }
    return (rows + columns).compactMap { line in
      line.first { pixels[$0 * 4 + 3] == 255 }.map {
        RGBColor(red: pixels[$0 * 4], green: pixels[$0 * 4 + 1], blue: pixels[$0 * 4 + 2])
      }
    }
  }

  @Test func `a sign bleeds into its own blue around its oval`() async throws {
    #expect(try await inks("flatpack-family", on: 0x00287A) == [0xFFFFFF, 0xD3122E])
    let image = try await logo("flatpack-family").image(on: RGBColor(hex: 0x00287A))
    func pixel(_ x: Int, _ y: Int) -> [UInt8] {
      Array(image.pixels[((y * image.width + x) * 4)...].prefix(4))
    }
    #expect(pixel(20, 100)[3] == 0)
    #expect(pixel(100, 256) == [0xFF, 0xFF, 0xFF, 0xFF])
    #expect(pixel(236, 256) == [0xD3, 0x12, 0x2E, 0xFF])
  }

  @Test(arguments: flat.keys + ["gem-og-glem"])
  func `a logo is never redrawn on its shades`(logo: String) async throws {
    let logo = try await self.logo(logo)
    #expect(logo.shades().allSatisfy { !logo.isRedrawn(on: $0) })
  }

  @Test(arguments: [0x4B2FB8, 0x371A94, 0x1D33C0, 0x38571A, 0x263E0F] as [UInt32])
  func `a sign keeps its plate on other colors close to it`(card: UInt32) async throws {
    #expect(try await inks("flatpack-family", on: card) == nil)
  }

  @Test func `a receipt keeps its outline on its own cream`() async throws {
    let inks = try #require(await inks("brutto-minus", on: 0xFFF4D9))
    #expect(inks.contains(0x000000))
  }

  @Test func `a tag at the edge of a receipt keeps its outline on its own coral`() async throws {
    #expect(try await inks("brutto-minus", on: 0xFF856E) == [0x000000, 0x652A7C, 0xFFF4D9])
  }

  @Test(
    arguments: [
      "brutto-minus": 0x652A7C, "flatpack-family": 0xD3122E, "laast-cykler": 0xFFC93C,
      "blankas": 0xF4B3C6, "tudsen": 0x2CC4B4,
    ] as [String: UInt32])
  func `a hole in the color of the card becomes transparent`(logo: String, background: UInt32)
    async throws
  {
    let others = try #require(Self.flat[logo]).subtracting([background])
    #expect(try await inks(logo, on: background) == others)
  }

  @Test(arguments: ["brutto-minus", "blankas"])
  func `the Lock Screen shows a logo without dark colors as it is`(name: String) async throws {
    let logo = try await logo(name)
    #expect(Set(Logo(logo.image(on: .black)).colors.map(\.hex)) == Self.flat[name])
  }

  @Test(arguments: flat.keys + ["gem-og-glem"])
  func `every logo is offered shades of its own hues`(logo: String) async throws {
    let shades = try await shades(logo)
    #expect(shades.count >= 3, "\(shades.map { String($0.hex, radix: 16) })")
    #expect(!shades.contains(.black) && !shades.contains(.white))
  }

  @Test(arguments: flat.keys + ["gem-og-glem"])
  func `drawing a logo again on the same card changes nothing`(logo: String) async throws {
    let logo = try await self.logo(logo)
    for color in logo.colors where logo.isRedrawn(on: color) {
      #expect(!Logo(logo.image(on: color)).isRedrawn(on: color))
    }
  }

  @Test func `a dark logo is offered a light shade first`() async throws {
    let first = try #require(await shades("laast-cykler").first)
    #expect(first.readableForeground == .black)
  }
}
