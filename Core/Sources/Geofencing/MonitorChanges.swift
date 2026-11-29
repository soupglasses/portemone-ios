// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

/// A circle that is being watched, and whether the phone was last seen in it, if that is known.
public struct MonitorRecord: Equatable, Sendable {
  public let id: String
  public let circle: StoreCircle?
  public let isInside: Bool?

  public init(id: String, circle: StoreCircle?, isInside: Bool?) {
    self.id = id
    self.circle = circle
    self.isInside = isInside
  }
}

extension MonitoredRegion {
  /// Of the circle whose exit replaces the region.
  public static let circleID = "region"

  /// What has to change for this region to be watched. A circle is replaced when its last known
  /// state is not the real one, as only changes from that state are reported.
  public func changes(
    from records: [MonitorRecord], inside: Set<String>
  ) -> (remove: [String], add: [(circle: StoreCircle, isInside: Bool)]) {
    let inside = inside.union([Self.circleID])
    let circle = radius.map { StoreCircle(id: Self.circleID, center: anchor, radius: $0) }
    let wanted = stores + [circle].compactMap(\.self)
    let kept = Set(
      records.filter { record in
        guard let circle = record.circle, wanted.contains(circle) else { return false }
        // The region's exit is handled as it is reported.
        return record.id == Self.circleID || record.isInside != !inside.contains(record.id)
      }.map(\.id))
    return (
      records.map(\.id).filter { !kept.contains($0) },
      wanted.filter { !kept.contains($0.id) }.map { ($0, inside.contains($0.id)) }
    )
  }
}
