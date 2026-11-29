// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// Draws a logo so that it can be recognized on a card of any color. The README explains the rules.
///
/// A shape in the color of the card becomes transparent, as the letter in a badge. So does the
/// plate around a logo where it hardly shows. Other outlines that hardly show are drawn in black or
/// white, the way brands print a reversed logo, and the marks on them that would be hard to read
/// become transparent.
struct LogoDrawing: Sendable {
  private enum Outcome {
    case kept, transparent
    case replaced(RGBColor)
  }

  private struct Shape {
    let ink: Int
    let area: Int
    /// Whether it meets the transparent surroundings of the logo.
    var isOutside = false
    var neighbors: Set<Int> = []
    /// What it has the longest edge with.
    var ground: Int?
  }

  private static let outside = -1
  private static let enclosed = -2

  private let bitmap: Bitmap
  private let inks: [RGBColor]
  private let shapes: [Shape]
  /// The shape of each pixel, or what kind of transparency it is.
  private let labels: [Int]
  /// The shape that surrounds all the others.
  private let plate: Int?

  /// The Oklab distance within which an outline is lost on the card.
  private static let close = 0.07
  /// The chroma below which a card is black, gray or white, where the distance to a dark or a pale
  /// color says little, and the contrast at which an outline shows there.
  private static let gray = 0.035
  private static let contrastOnGray = 1.6
  /// The contrast at which a mark is easy to read on a shape drawn again.
  private static let markContrast = 2.4
  /// The contrast, or else the difference in hue, with which an outline suits a card.
  private static let goodContrast = 1.8
  private static let goodHue = 0.25

  /// - Parameter inks: The colors that the logo consists of, as ``LogoPalette/colors`` has them.
  init(_ bitmap: Bitmap, inks: [RGBColor]) {
    let (pixels, width, height) = (bitmap.pixels, bitmap.width, bitmap.height)
    self.bitmap = bitmap
    self.inks = inks
    let raster = Raster(width: width, height: height)
    let nearest = (0..<width * height).map { index -> Int? in
      guard pixels[index * 4 + 3] >= 128, !inks.isEmpty else { return nil }
      let color = Vector(premultiplied: pixels, at: index)
      return inks.indices.min {
        color.distance(to: Vector(inks[$0])) < color.distance(to: Vector(inks[$1]))
      }
    }

    var labels = [Int?](repeating: nil, count: width * height)
    var seen = [Bool](repeating: false, count: width * height)
    for start in labels.indices where labels[start] == nil && nearest[start] == nil {
      // Holes take the opposite connectivity of the shapes around them.
      let region = raster.region(from: start, diagonal: false, seen: &seen) { nearest[$0] == nil }
      let label = region.contains(where: raster.isBorder) ? Self.outside : Self.enclosed
      for index in region { labels[index] = label }
    }
    var shapes: [Shape] = []
    for start in labels.indices where labels[start] == nil {
      let ink = nearest[start]!
      let region = raster.region(from: start, diagonal: true, seen: &seen) { nearest[$0] == ink }
      for index in region { labels[index] = shapes.count }
      shapes.append(Shape(ink: ink, area: region.count))
    }

    // A few pixels of contact are the ragged end of a blended edge.
    var contacts = [[Int: Int]](repeating: [:], count: shapes.count)
    for index in labels.indices {
      guard let label = labels[index], label >= 0 else { continue }
      if raster.isBorder(index) { contacts[label][Self.outside, default: 0] += 1 }
      for neighbor in raster.neighbors(of: index, diagonal: false) {
        if let other = labels[neighbor], other != label { contacts[label][other, default: 0] += 1 }
      }
    }
    for (label, contact) in contacts.enumerated() {
      let perimeter = contact.values.reduce(0, +)
      shapes[label].ground = contact.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
      for (other, count) in contact where count * 20 >= perimeter {
        if other >= 0 {
          shapes[label].neighbors.insert(other)
        } else if other == Self.outside {
          shapes[label].isOutside = true
        }
      }
    }
    self.shapes = shapes
    self.labels = labels.map { $0! }

    let outline = contacts.map { $0[Self.outside] ?? 0 }
    let total = shapes.reduce(0) { $0 + $1.area }
    let inside = labels.indices.filter { labels[$0] != Self.outside }
    let columns = inside.map { $0 % width }
    let rows = inside.map { $0 / width }
    plate = outline.indices.max { outline[$0] < outline[$1] }.flatMap { label in
      let frame =
        (columns.max()! - columns.min()! + 1) * (rows.max()! - rows.min()! + 1)
      let content = total - shapes[label].area
      let surrounds = outline[label] * 5 >= outline.reduce(0, +) * 4
      return surrounds && inside.count * 10 >= frame * 9 && content * 50 >= total ? label : nil
    }
  }

  /// The color of the sign that the logo is printed on, if it has one.
  var plateColor: RGBColor? { plate.map { inks[shapes[$0].ink] } }

  func isRedrawn(on card: RGBColor) -> Bool { changes(outcomes(on: card)).contains(true) }

  private func changes(_ outcomes: [Outcome]) -> [Bool] {
    outcomes.map { if case .kept = $0 { false } else { true } }
  }

  /// The logo for a card of this color.
  func image(on card: RGBColor) -> Bitmap {
    let outcomes = outcomes(on: card)
    let changes = changes(outcomes)
    guard changes.contains(true) else { return bitmap }
    let (pixels, width, height) = (bitmap.pixels, bitmap.width, bitmap.height)
    let raster = Raster(width: width, height: height)
    var drawn = pixels
    for index in labels.indices where pixels[index * 4 + 3] > 0 {
      let around = [index] + raster.neighbors(of: index, diagonal: true)
      let nearby = around.map { labels[$0] }.filter { $0 >= 0 }
      guard let own = nearby.first else { continue }
      let other = nearby.first { $0 != own }
      guard changes[own] || other.map({ changes[$0] }) == true else { continue }
      var color = paint(own, outcomes[own])
      if let other {
        // An edge is a mix of two colors, and stays the same mix of the new ones.
        let share = Vector(premultiplied: pixels, at: index)
          .share(of: Vector(inks[shapes[own].ink]), over: Vector(inks[shapes[other].ink]))
        let rest = paint(other, outcomes[other])
        color.value = color.value * share + rest.value * (1 - share)
        color.alpha = color.alpha * share + rest.alpha * (1 - share)
      }
      let alpha = Double(pixels[index * 4 + 3]) / 255
      drawn[index * 4] = color.value.x.channel(alpha)
      drawn[index * 4 + 1] = color.value.y.channel(alpha)
      drawn[index * 4 + 2] = color.value.z.channel(alpha)
      drawn[index * 4 + 3] = (color.alpha * 255).channel(alpha)
    }
    return Bitmap(premultiplied: drawn, width: width, height: height)
  }

  private func paint(_ shape: Int, _ outcome: Outcome) -> (value: Vector, alpha: Double) {
    switch outcome {
    case .kept: (Vector(inks[shapes[shape].ink]), 1)
    case .replaced(let color): (Vector(color), 1)
    case .transparent: (Vector(.black), 0)
    }
  }

  /// Whether the logo stands out well from this card without a change.
  func suits(_ card: RGBColor) -> Bool {
    let outline = plate.map { [shapes[$0]] } ?? shapes.filter(\.isOutside)
    let background = Oklab(card)
    return !isRedrawn(on: card)
      && outline.allSatisfy { shape in
        let ink = inks[shape.ink]
        return ink.contrast(with: card) >= Self.goodContrast
          || Oklab(ink).chromaDistance(to: background) >= Self.goodHue
      }
  }

  private func outcomes(on card: RGBColor) -> [Outcome] {
    let background = Oklab(card)
    let isCard = inks.map { Oklab($0).distance(to: background) < Oklab.same }
    let shows = inks.map { ink in
      Oklab(ink).distance(to: background) >= Self.close
        && (background.chroma >= Self.gray || ink.contrast(with: card) >= Self.contrastOnGray)
    }
    let foreground = card.readableForeground
    let removed = plate.flatMap { shows[shapes[$0].ink] ? nil : $0 }

    // A full rectangle of one ink is a picture whose details are too small to be inks.
    if shapes.first?.area == labels.count { return [.kept] }
    let removedInk = removed.map { shapes[$0].ink }
    var outcomes = shapes.map { shape -> Outcome in
      isCard[shape.ink] || shape.ink == removedInk ? .transparent : .kept
    }
    // On its plate, or on a card of the same color, a logo is as its owner made it.
    if let plate, removed == nil || isCard[shapes[plate].ink] { return outcomes }
    for (index, shape) in shapes.enumerated() {
      let isEdge = shape.isOutside || removed.map(shape.neighbors.contains) == true
      guard isEdge, shape.ink != removedInk, !shows[shape.ink] else { continue }
      outcomes[index] = .replaced(foreground)
      for neighbor in shape.neighbors where shapes[neighbor].ground == index {
        guard neighbor != removed, case .kept = outcomes[neighbor] else { continue }
        if inks[shapes[neighbor].ink].contrast(with: foreground) < Self.markContrast {
          outcomes[neighbor] = .transparent
          // The counters of a letter follow the shape that it is on.
          for counter in shapes[neighbor].neighbors where shapes[counter].ink == shape.ink {
            outcomes[counter] = .replaced(foreground)
          }
        }
      }
    }
    return outcomes
  }
}

private struct Raster {
  let width: Int
  let height: Int

  func isBorder(_ index: Int) -> Bool {
    let (x, y) = (index % width, index / width)
    return x == 0 || y == 0 || x == width - 1 || y == height - 1
  }

  func neighbors(of index: Int, diagonal: Bool) -> [Int] {
    let (x, y) = (index % width, index / width)
    var result: [Int] = []
    result.reserveCapacity(8)
    for dy in -1...1 where (0..<height).contains(y + dy) {
      for dx in -1...1 where (0..<width).contains(x + dx) {
        if (dx == 0 && dy == 0) || (!diagonal && dx != 0 && dy != 0) { continue }
        result.append((y + dy) * width + x + dx)
      }
    }
    return result
  }

  func region(
    from start: Int, diagonal: Bool, seen: inout [Bool], where belongs: (Int) -> Bool
  ) -> [Int] {
    seen[start] = true
    var region = [start]
    var next = 0
    while next < region.count {
      for neighbor in neighbors(of: region[next], diagonal: diagonal)
      where !seen[neighbor] && belongs(neighbor) {
        seen[neighbor] = true
        region.append(neighbor)
      }
      next += 1
    }
    return region
  }
}

private typealias Vector = SIMD3<Double>

extension Vector {
  fileprivate init(_ color: RGBColor) {
    self.init(Double(color.red), Double(color.green), Double(color.blue))
  }

  fileprivate init(premultiplied pixels: [UInt8], at index: Int) {
    let color = Self(
      Double(pixels[index * 4]), Double(pixels[index * 4 + 1]), Double(pixels[index * 4 + 2]))
    self = color / (Double(pixels[index * 4 + 3]) / 255)
  }

  private func dot(_ other: Self) -> Double { (self * other).sum() }

  fileprivate func distance(to other: Self) -> Double {
    let difference = self - other
    return difference.dot(difference)
  }

  /// How much of `color` this mix of it and `other` has.
  fileprivate func share(of color: Self, over other: Self) -> Double {
    let line = color - other
    let length = line.dot(line)
    return length == 0 ? 0 : Swift.min(Swift.max((self - other).dot(line) / length, 0), 1)
  }
}

extension Double {
  fileprivate func channel(_ alpha: Double) -> UInt8 {
    UInt8(min(max(self * alpha, 0), 255).rounded())
  }
}
