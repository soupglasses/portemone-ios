// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Foundation
import Geofencing

/// Cards split for display. Distance ranks them; only presence decides which are nearby.
public struct WalletSections: Equatable, Sendable {
  public struct NearbyCard: Identifiable, Equatable, Sendable {
    public let card: Card
    public let store: Store
    public var id: Card.ID { card.id }
  }

  public let nearby: [NearbyCard]
  public let other: [Card]
  public let inactive: [Card]

  public init(cards: [Card], inside: Set<Store.ID>, position: Coordinate?, at date: Date) {
    func distance(_ store: Store) -> Double {
      position?.distance(to: store.coordinate) ?? 0
    }
    let usable = cards.filter { $0.isUsable(at: date) }
    let matches = usable.compactMap { card -> NearbyCard? in
      card.stores.filter { inside.contains($0.id) }
        .min { distance($0) < distance($1) }
        .map { NearbyCard(card: card, store: $0) }
    }
    nearby = matches.enumerated()
      .sorted { (distance($0.element.store), $0.offset) < (distance($1.element.store), $1.offset) }
      .map(\.element)
    let nearbyIDs = Set(matches.map(\.id))
    other = usable.filter { !nearbyIDs.contains($0.id) }
    inactive = cards.filter { !$0.isUsable(at: date) }
  }
}

extension Card {
  /// How far the nearest store is, in steps that a person estimates in: 100 m, and 1 km from 10 km.
  public func distance(from position: Coordinate) -> Double? {
    stores.map { position.distance(to: $0.coordinate) }.min().map { meters in
      let step = meters < 10_000 ? 100.0 : 1_000
      return max((meters / step).rounded() * step, step)
    }
  }
}

public struct LocationFix: Hashable, Sendable {
  public let coordinate: Coordinate
  public let accuracy: Double
  public let date: Date

  public init(coordinate: Coordinate, accuracy: Double, date: Date) {
    self.coordinate = coordinate
    self.accuracy = accuracy
    self.date = date
  }

  public func isUsable(at now: Date) -> Bool {
    (0...1000).contains(accuracy) && (0...30).contains(now.timeIntervalSince(date))
  }
}

extension Set where Element == Store.ID {
  /// Presence after a fix: entering needs certainty, and uncertainty at a boundary keeps the state.
  ///
  /// - Parameter events: When each store was last reached or left. A fix from before that is older
  ///   news about the store.
  public func updated(
    with fix: LocationFix, stores: [Store], events: [Store.ID: Date] = [:], at now: Date
  ) -> Self {
    let known = intersection(stores.map(\.id))
    guard fix.isUsable(at: now) else { return known }
    return Set(
      stores.filter { store in
        if let event = events[store.id], event > fix.date { return contains(store.id) }
        let distance = fix.coordinate.distance(to: store.coordinate)
        return distance + fix.accuracy <= store.radius
          || contains(store.id) && distance - fix.accuracy <= store.radius
      }.map(\.id))
  }
}
