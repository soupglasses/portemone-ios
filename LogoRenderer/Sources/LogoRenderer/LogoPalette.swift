// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Foundation

/// The colors of a logo.
struct LogoPalette: Sendable {
  /// Values of pixels in the logo, never blends: its flat colors as they are, and what remains,
  /// such as a gradient, generalized into the pixels that represent it best.
  let colors: [RGBColor]

  init(_ bitmap: Bitmap) {
    // The blended pixels along edges belong to no color of the logo. A logo of hairlines has
    // nothing else.
    var counts = bitmap.counts(includingEdges: false)
    if counts.isEmpty { counts = bitmap.counts(includingEdges: true) }

    let samples =
      counts
      .map { Sample(color: RGBColor(hex: $0.key), count: $0.value) }
      .sorted { ($0.count, $1.color.hex) > ($1.count, $0.color.hex) }
    let total = samples.reduce(0) { $0 + $1.count }
    var groups = Self.flat(samples, total: total)
    let remaining = samples.filter { sample in
      !groups.contains { $0.lab.distance(to: sample.lab) < Oklab.similar }
    }
    let flat = groups
    groups += Self.generalized(remaining).filter { group in
      !flat.contains { $0.lab.distance(to: group.lab) < Self.distinct }
    }

    self.samples = samples
    let ranked =
      groups
      .filter { $0.count * 100 >= total }
      .map { group in
        let share = Double(group.count) / Double(total)
        return (
          color: group.color, isLegible: Self.isLegible(samples, total, on: group.color),
          score: share.squareRoot() * (0.05 + group.lab.chroma)
        )
      }
      // A color that hides the whole logo is a last resort.
      .sorted { ($0.isLegible ? 1 : 0, $0.score) > ($1.isLegible ? 1 : 0, $1.score) }
    colors = ranked.prefix(Self.limit).map(\.color)
  }

  /// Darker and lighter versions of the two main hues, or of gray for a logo without one, on which
  /// the logo stands out without a change. Those on which it shows best come first.
  func shades(for drawing: LogoDrawing) -> [RGBColor] {
    var hues: [Oklab] = []
    for color in colors.map({ Oklab($0) }) where color.chroma >= Self.colorful {
      if hues.count < 2, !hues.contains(where: { $0.hasHue(of: color) }) { hues.append(color) }
    }
    if hues.isEmpty { hues = colors.prefix(1).map { Oklab($0) } }
    var shades: [RGBColor] = []
    let candidates =
      hues.map(\.deep) + hues.map(\.pale) + hues.map(\.dark) + hues.map(\.soft)
      + hues.map(\.night) + hues.map(\.light)
    for shade in candidates where shades.count < 4 && drawing.suits(shade) {
      let lab = Oklab(shade)
      let taken = (colors + shades).contains { Oklab($0).distance(to: lab) < Oklab.similar }
      if !taken { shades.append(shade) }
    }
    return
      shades
      .map { shade in
        let background = Oklab(shade)
        let distance = samples.reduce(0) {
          $0 + $1.lab.distance(to: background) * Double($1.count)
        }
        return (shade, distance)
      }
      .sorted { $0.1 > $1.1 }
      .map(\.0)
  }

  private let samples: [Sample]

  private static let limit = 5

  /// Whether enough of the logo stands out from a card of this color.
  private static func isLegible(_ samples: [Sample], _ total: Int, on color: RGBColor) -> Bool {
    let background = Oklab(color)
    let count = samples.reduce(0) {
      $1.lab.distance(to: background) >= Oklab.visible ? $0 + $1.count : $0
    }
    return count * 20 >= total
  }

  /// Oklab distances from which colors look different, and within which they share a gradient.
  private static let distinct = 0.1
  private static let gradient = 0.18
  /// The chroma from which a color has a hue to speak of.
  private static let colorful = 0.04

  /// Values that make up most of the pixels that look like them.
  private static func flat(_ samples: [Sample], total: Int) -> [Sample] {
    var flat: [Sample] = []
    for sample in samples {
      guard sample.count * 100 >= total else { break }
      guard !flat.contains(where: { $0.lab.distance(to: sample.lab) < distinct }) else { continue }
      let alike = samples.reduce(0) {
        $1.lab.distance(to: sample.lab) < Oklab.similar ? $0 + $1.count : $0
      }
      if sample.count * 2 >= alike { flat.append(Sample(color: sample.color, count: alike)) }
    }
    return flat
  }

  /// K-means in which every result is the pixel nearest its cluster's center.
  private static func generalized(_ samples: [Sample]) -> [Sample] {
    // A coarse grid keeps photographs, where nearly every pixel differs, fast.
    let cells = Dictionary(grouping: samples, by: \.lab.cell).values
      .map { members in
        (lab: Oklab.mean(members), count: members.reduce(0) { $0 + $1.count })
      }
      .sorted {
        ($0.count, $0.lab.lightness, $0.lab.a, $0.lab.b)
          > ($1.count, $1.lab.lightness, $1.lab.a, $1.lab.b)
      }
    var centers: [Oklab] = []
    for cell in cells where !centers.contains(where: { $0.distance(to: cell.lab) < gradient }) {
      centers.append(cell.lab)
    }
    for _ in 0..<8 {
      let clusters = Dictionary(grouping: cells) { nearest(to: $0.lab, in: centers) }
      for (index, members) in clusters { centers[index] = Oklab.mean(members) }
    }
    return Dictionary(grouping: samples) { nearest(to: $0.lab, in: centers) }
      .compactMap { index, members in
        let center = centers[index]
        return
          members
          .min {
            ($0.lab.distance(to: center), $0.color.hex)
              < ($1.lab.distance(to: center), $1.color.hex)
          }
          .map { Sample(color: $0.color, count: members.reduce(0) { $0 + $1.count }) }
      }
  }

  private static func nearest(to lab: Oklab, in centers: [Oklab]) -> Int {
    centers.indices.min { centers[$0].distance(to: lab) < centers[$1].distance(to: lab) } ?? 0
  }
}

private struct Sample: Sendable {
  let color: RGBColor
  let lab: Oklab
  let count: Int

  init(color: RGBColor, count: Int) {
    self.color = color
    self.count = count
    lab = Oklab(color)
  }
}

extension Bitmap {
  fileprivate func counts(includingEdges: Bool) -> [UInt32: Int] {
    var counts: [UInt32: Int] = [:]
    for y in 0..<height {
      for x in 0..<width {
        guard let key = opaque(x, y), includingEdges || isInterior(x, y, key) else { continue }
        counts[key, default: 0] += 1
      }
    }
    return counts
  }

  private func opaque(_ x: Int, _ y: Int) -> UInt32? {
    let offset = (y * width + x) * 4
    guard pixels[offset + 3] == 255 else { return nil }
    return RGBColor(
      red: pixels[offset], green: pixels[offset + 1], blue: pixels[offset + 2]
    ).hex
  }

  /// Whether the neighbors nearly share the color. The small tolerance admits gradients and noise.
  private func isInterior(_ x: Int, _ y: Int, _ key: UInt32) -> Bool {
    for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
      let (nx, ny) = (x + dx, y + dy)
      guard (0..<width).contains(nx), (0..<height).contains(ny) else { continue }
      guard let neighbor = opaque(nx, ny) else { return false }
      for shift in [0, 8, 16] as [UInt32] {
        let difference = Int(key >> shift & 0xFF) - Int(neighbor >> shift & 0xFF)
        if abs(difference) > 12 { return false }
      }
    }
    return true
  }
}

/// Bjorn Ottosson's perceptual color space, https://bottosson.github.io/posts/oklab/
struct Oklab: Sendable {
  /// The distance up to which colors pass for the same one.
  static let same = 0.03
  /// The distance up to which they look alike.
  static let similar = 0.06
  ///The distance at which a color shows on another.
  static let visible = 0.15

  var lightness = 0.0
  var a = 0.0
  var b = 0.0

  init() {}

  init(_ color: RGBColor) {
    let (red, green, blue) = color.linear
    let l = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
    let m = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
    let s = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
    lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
    a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
    b = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
  }

  fileprivate static func mean(_ samples: [Sample]) -> Self {
    mean(samples.map { ($0.lab, $0.count) })
  }

  static func mean(_ members: [(lab: Oklab, count: Int)]) -> Self {
    var sum = Self()
    var total = 0.0
    for (lab, count) in members {
      let weight = Double(count)
      sum.lightness += lab.lightness * weight
      sum.a += lab.a * weight
      sum.b += lab.b * weight
      total += weight
    }
    sum.lightness /= total
    sum.a /= total
    sum.b /= total
    return sum
  }

  var chroma: Double { hypot(a, b) }

  var night: RGBColor { shade(lightness: 0.17, chroma: 0.05) }
  var light: RGBColor { shade(lightness: 0.95, chroma: 0.035) }
  var deep: RGBColor { shade(lightness: 0.24, chroma: 0.07) }
  var dark: RGBColor { shade(lightness: 0.4, chroma: 0.1) }
  var soft: RGBColor { shade(lightness: 0.8, chroma: 0.11) }
  var pale: RGBColor { shade(lightness: 0.89, chroma: 0.07) }

  func hasHue(of other: Self) -> Bool {
    let angle = abs(atan2(b, a) - atan2(other.b, other.a))
    return min(angle, 2 * .pi - angle) < .pi / 6
  }

  private func shade(lightness: Double, chroma target: Double) -> RGBColor {
    var shade = Self()
    shade.lightness = lightness
    var scale = chroma == 0 ? 0 : min(target, chroma) / chroma
    for _ in 0..<20 {
      shade.a = a * scale
      shade.b = b * scale
      if let color = shade.rgb { return color }
      scale *= 0.8
    }
    return lightness > 0.5 ? .white : .black
  }

  /// Nil for a color that sRGB lacks.
  private var rgb: RGBColor? {
    let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
    let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
    let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
    func channel(_ linear: Double) -> UInt8? {
      guard (-0.0005...1.0005).contains(linear) else { return nil }
      let value = linear <= 0.0031308 ? linear * 12.92 : 1.055 * pow(linear, 1 / 2.4) - 0.055
      return UInt8((min(max(value, 0), 1) * 255).rounded())
    }
    guard
      let red = channel(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
      let green = channel(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
      let blue = channel(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
    else { return nil }
    return RGBColor(red: red, green: green, blue: blue)
  }

  var cell: SIMD3<Int> {
    SIMD3(Int((lightness * 50).rounded()), Int((a * 50).rounded()), Int((b * 50).rounded()))
  }

  /// The distance apart from lightness.
  func chromaDistance(to other: Self) -> Double { hypot(a - other.a, b - other.b) }

  func distance(to other: Self) -> Double {
    let (dl, da, db) = (lightness - other.lightness, a - other.a, b - other.b)
    return (dl * dl + da * da + db * db).squareRoot()
  }
}
