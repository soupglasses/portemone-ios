// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import LogoRenderer
import Testing

/// Logos drawn as text: `.` is transparent, and letters are inks, each a square of pixels.
struct LogoDrawingTests {
  private static let inks: [Character: RGBColor] = [
    "G": RGBColor(hex: 0x0B4F47), "Y": RGBColor(hex: 0xFFC93C), "W": .white, "K": .black,
  ]
  private static let square = 8

  private func logo(_ rows: [String]) -> Logo {
    let lines = rows.map { row in
      row.flatMap { symbol -> [UInt8] in
        let color = Self.inks[symbol]
        let pixel = [color?.red ?? 0, color?.green ?? 0, color?.blue ?? 0, color == nil ? 0 : 255]
        return Array(repeating: pixel, count: Self.square).flatMap(\.self)
      }
    }
    return Logo(
      Bitmap(
        premultiplied: lines.flatMap { Array(repeating: $0, count: Self.square).flatMap(\.self) },
        width: rows[0].count * Self.square, height: rows.count * Self.square))
  }

  /// Nil when the logo stays as it is.
  private func draw(_ rows: [String], on card: Character) -> [String]? {
    let logo = logo(rows)
    guard logo.isRedrawn(on: Self.inks[card]!) else { return nil }
    let drawn = logo.image(on: Self.inks[card]!)
    return rows.indices.map { y in
      String(
        (0..<rows[0].count).map { x -> Character in
          let (row, column) = (y * Self.square + Self.square / 2, x * Self.square + Self.square / 2)
          let pixel = Array(drawn.pixels[((row * drawn.width + column) * 4)...].prefix(4))
          if pixel[3] == 0 { return "." }
          let color = RGBColor(red: pixel[0], green: pixel[1], blue: pixel[2])
          return Self.inks.first { $0.value == color }?.key ?? "?"
        })
    }
  }

  private let badge = [
    ".......", ".GGGGG.", ".GYYYG.", ".GYGYG.", ".GYYYG.", ".GGGGG.", ".......",
  ]

  @Test func `only the shape at the outside is replaced and the hole becomes transparent`() {
    #expect(
      draw(
        [
          "...G.....", "...G.....", ".GGGGGGG.", ".GGKKKGG.", ".GGKGKGG.", ".GGKKKGG.", ".GGGGGGG.",
        ],
        on: "G")
        == [
          "...W.....", "...W.....", ".WWWWWWW.", ".WWKKKWW.", ".WWK.KWW.", ".WWKKKWW.", ".WWWWWWW.",
        ])
  }

  @Test func `a surrounded shape in the card's color becomes transparent`() {
    #expect(
      draw(badge, on: "Y")
        == [".......", ".GGGGG.", ".G...G.", ".G.G.G.", ".G...G.", ".GGGGG.", "......."])
  }

  @Test func `a plate in the color of the card disappears`() {
    #expect(
      draw(["GGGGG", "GYYYG", "GYYYG", "GYYYG", "GGGGG"], on: "G")
        == [".....", ".YYY.", ".YYY.", ".YYY.", "....."])
  }

  @Test func `a logo that shows is kept`() {
    #expect(draw(badge, on: "W") == nil)
    #expect(logo(badge).image(on: .white) == logo(badge).image(on: RGBColor(hex: 0x00FF00)))
  }

  @Test func `a light card gets black`() {
    #expect(
      draw([".....", ".YYY.", ".YYY.", "....."], on: "Y")
        == [".....", ".KKK.", ".KKK.", "....."])
  }

  @Test func `a mark that is hard to read on the replacement becomes transparent`() {
    #expect(
      draw(
        ["...G.....", "...G.....", ".GGGGGGG.", ".GGYYYGG.", ".GGGGGGG.", ".GGGGGGG."],
        on: "G")?[3] == ".WW...WW.")
  }

  @Test func `the counter of a letter follows the shape that the letter is on`() {
    #expect(
      draw(
        [
          "...G.....", "...G.....", ".GGGGGGG.", ".GGYYYGG.", ".GGYGYGG.", ".GGYYYGG.", ".GGGGGGG.",
        ],
        on: "G")?[4] == ".WW.W.WW.")
  }

  @Test func `marks on a plate that disappears are redrawn`() {
    #expect(
      draw(["YYYYY", "YWWWY", "YWGWY", "YWWWY", "YYYYY"], on: "W")
        == [".....", ".KKK.", ".K.K.", ".KKK.", "....."])
  }

  @Test func `a shape beside another keeps its outline`() {
    #expect(
      draw(["........", ".GGGGYY.", ".GGGGYY.", "........"], on: "Y")
        == ["........", ".GGGGKK.", ".GGGGKK.", "........"])
  }

  @Test func `transparency inside a logo is a hole too`() {
    // The yellow ring meets transparency only inside the green one.
    let ring = [
      "GGGGGGGGG", "GYYYYYYYG", "GYYYYYYYG", "GYY...YYG", "GYYYYYYYG", "GYYYYYYYG", "GGGGGGGGG",
    ]
    #expect(draw(ring, on: "Y")?[3] == "G.......G")
  }

  @Test func `the background of an opaque image merges with the card`() {
    #expect(
      draw(["WWWWW", "WWGWW", "WWGWW", "WWWWW"], on: "W")
        == [".....", "..G..", "..G..", "....."])
  }

  @Test func `blended edges move to the new colors without a fringe`() {
    let (green, yellow) = (RGBColor(hex: 0x0B4F47), RGBColor(hex: 0xFFC93C))
    func mix(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8((Int(a) + Int(b)) / 2) }
    let blend = RGBColor(
      red: mix(green.red, yellow.red), green: mix(green.green, yellow.green),
      blue: mix(green.blue, yellow.blue))
    let row: [RGBColor?] =
      Array(repeating: green, count: 40) + [blend] + Array(repeating: yellow, count: 16) + [nil]
    let pixels = (0..<24).flatMap { _ in
      row.flatMap { color -> [UInt8] in
        guard let color else { return [0, 0, 0, 0] }
        return [color.red, color.green, color.blue, 255]
      }
    }
    let drawn = Logo(Bitmap(premultiplied: pixels, width: 58, height: 24)).image(on: green)
    let edge = drawn.pixels[((12 * 58 + 40) * 4)...].prefix(3)
    let expected = [yellow.red, yellow.green, yellow.blue].map { mix(255, $0) }
    for (value, wanted) in zip(edge, expected) { #expect(abs(Int(value) - Int(wanted)) <= 2) }
  }

  @Test func `soft outlines keep their transparency`() {
    let half: [UInt8] = [5, 39, 35, 128]
    let full: [UInt8] = [11, 79, 71, 255]
    let clear: [UInt8] = [0, 0, 0, 0]
    let row = clear + half + Array(repeating: full, count: 20).flatMap(\.self) + half + clear
    let pixels =
      Array(repeating: clear, count: 24).flatMap(\.self)
      + Array(repeating: row, count: 10).flatMap(\.self)
    let drawn = Logo(Bitmap(premultiplied: pixels, width: 24, height: 11))
      .image(on: RGBColor(hex: 0x0B4F47))
    #expect(Array(drawn.pixels[((5 * 24 + 1) * 4)...].prefix(4)) == [128, 128, 128, 128])
  }
}
