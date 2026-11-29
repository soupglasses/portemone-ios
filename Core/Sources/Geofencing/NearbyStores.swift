// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Foundation

public struct Coordinate: Hashable, Codable, Sendable {
  public let latitude: Double
  public let longitude: Double

  public init(latitude: Double, longitude: Double) {
    self.latitude = latitude
    self.longitude = longitude
  }

  public func distance(to other: Coordinate) -> Double {
    let latitude1 = latitude * .pi / 180
    let latitude2 = other.latitude * .pi / 180
    let a =
      pow(sin((latitude2 - latitude1) / 2), 2)
      + cos(latitude1) * cos(latitude2)
      * pow(sin((other.longitude - longitude) * .pi / 180 / 2), 2)
    return 6_371_000 * 2 * asin(sqrt(min(max(a, 0), 1)))
  }
}

public struct StoreCircle: Hashable, Codable, Sendable {
  public let id: String
  public let center: Coordinate
  public let radius: Double

  public init(id: String, center: Coordinate, radius: Double) {
    self.id = id
    self.center = center
    self.radius = radius
  }

  func boundaryDistance(from position: Coordinate) -> Double {
    max(position.distance(to: center) - radius, 0)
  }
}

/// The stores to monitor around an anchor, and the circle whose exit replaces them.
public struct MonitoredRegion: Equatable, Codable, Sendable {
  /// iOS monitors at most 20 conditions per app.
  public static let conditionLimit = 20
  public static let minimumRadius = 100.0
  /// A circle this wide is left by travelling, and not by moving among many stores.
  static let wideRadius = 25_000.0

  public let anchor: Coordinate
  public let stores: [StoreCircle]
  /// Of the circle whose exit replaces the region. Nil when every store is monitored, so that
  /// nothing has to follow the phone, however far it travels.
  public let radius: Double?

  /// - Parameter accuracy: How far off the position may be. The circle is at least that wide, so that
  ///   an uncertain position does not leave it at once.
  /// - Parameter maximumRadius: The widest circle that the device monitors.
  public init(
    around position: Coordinate, accuracy: Double = 0, maximumRadius: Double = .infinity,
    from catalog: [StoreCircle]
  ) {
    var seen = Set<String>()
    let ranked =
      catalog
      .filter { seen.insert($0.id).inserted }
      .map { store in
        (
          store: store, boundary: store.boundaryDistance(from: position),
          distance: position.distance(to: store.center)
        )
      }
      .sorted { ($0.boundary, $0.distance, $0.store.id) < ($1.boundary, $1.distance, $1.store.id) }

    anchor = position
    guard ranked.count > Self.conditionLimit else {
      stores = ranked.map(\.store)
      radius = nil
      return
    }
    // The circle takes one condition.
    let selected = ranked.prefix(Self.conditionLimit - 1)
    stores = selected.map(\.store)
    // Half the way to the nearest unmonitored store, so it is picked up before it is reached. The
    // circle grows with that distance, so a long journey leaves ever fewer of them.
    radius = min(
      max(ranked[selected.count].boundary / 2, Self.minimumRadius, accuracy), maximumRadius)
  }

  public func contains(_ position: Coordinate) -> Bool {
    radius.map { anchor.distance(to: position) <= $0 } ?? true
  }

  public var isLimitedByDensity: Bool { radius.map { $0 < Self.wideRadius } ?? false }

  /// Whether a better position would change nothing: the phone is outside every monitored store and
  /// well within the circle, even when the anchor is as far off as `accuracy`.
  public func isCertain(within accuracy: Double) -> Bool {
    stores.allSatisfy { $0.boundaryDistance(from: anchor) > accuracy }
      && radius.map { $0 > 2 * accuracy } ?? true
  }
}

extension Coordinate {
  /// How far around this point a map shows: out to the farthest store that is near, and never as
  /// far as the stores of another city or country.
  public func mapRadius(fitting stores: [StoreCircle], limit: Double = 15_000) -> Double {
    let near = stores.map { distance(to: $0.center) + $0.radius }.filter { $0 <= limit }
    return near.max().map { max($0, 500) } ?? limit
  }
}
