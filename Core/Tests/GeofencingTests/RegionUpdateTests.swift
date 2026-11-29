// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Geofencing
import Testing

private let here = Coordinate(latitude: 55.676, longitude: 12.568)
private let twoKilometersAway = Coordinate(latitude: 55.694, longitude: 12.568)
private let crowded = (0..<50).map {
  StoreCircle(id: "\($0)", center: here, radius: 100)
}

@Test func `an uncertain position stays inside its own region`() {
  let region = MonitoredRegion(around: here, accuracy: 3_000, from: crowded)
  #expect(region.contains(twoKilometersAway))
}

private let shop = StoreCircle(id: "shop", center: here, radius: 100)
private let region = MonitoredRegion(around: here, from: [shop])

/// What is watched once the changes are made.
private func records(inside: Bool?) -> [MonitorRecord] {
  region.changes(from: [], inside: []).add.map {
    MonitorRecord(
      id: $0.circle.id, circle: $0.circle, isInside: $0.circle.id == shop.id ? inside : true)
  }
}

@Test func `a new region watches its stores from where the phone is`() {
  let changes = region.changes(from: [], inside: ["shop"])
  #expect(changes.remove.isEmpty)
  #expect(changes.add.map(\.circle) == [shop])
  #expect(changes.add.map(\.isInside) == [true])
}

@Test func `a region with more stores than it monitors watches its own exit`() {
  let changes = MonitoredRegion(around: here, from: crowded).changes(from: [], inside: [])
  let circle = changes.add.first { $0.circle.id == MonitoredRegion.circleID }
  #expect(changes.add.count == MonitoredRegion.conditionLimit)
  #expect(circle?.isInside == true)
}

@Test func `the circle is given up once every store is monitored`() {
  let before = MonitoredRegion(around: here, from: crowded).changes(from: [], inside: [])
  let records = before.add.map {
    MonitorRecord(id: $0.circle.id, circle: $0.circle, isInside: $0.isInside)
  }
  let changes = region.changes(from: records, inside: [])
  #expect(changes.remove.contains(MonitoredRegion.circleID))
  #expect(changes.add.map(\.circle) == [shop])
}

@Test(arguments: [nil, true, false] as [Bool?])
func `what is watched already is left alone`(state: Bool?) {
  let changes = region.changes(from: records(inside: state), inside: state == true ? ["shop"] : [])
  #expect(changes.remove.isEmpty)
  #expect(changes.add.isEmpty)
}

@Test(arguments: [true, false])
func `a store is watched anew when its last reported state is not the real one`(isInside: Bool) {
  let changes = region.changes(
    from: records(inside: !isInside), inside: isInside ? ["shop"] : [])
  #expect(changes.remove == ["shop"])
  #expect(changes.add.map(\.circle) == [shop])
  #expect(changes.add.map(\.isInside) == [isInside])
}

@Test func `stores that moved or are gone are no longer watched`() {
  let moved = StoreCircle(id: "shop", center: twoKilometersAway, radius: 100)
  let gone = MonitorRecord(
    id: "gone", circle: StoreCircle(id: "gone", center: here, radius: 100), isInside: false)
  let next = MonitoredRegion(around: here, from: [moved])
  let changes = next.changes(from: records(inside: false) + [gone], inside: [])
  #expect(Set(changes.remove) == ["shop", "gone"])
  #expect(changes.add.map(\.circle) == [moved])
}

@Test func `a certain position among many stores is soon left`() {
  let region = MonitoredRegion(around: here, accuracy: 10, from: crowded)
  #expect(region.contains(here))
  #expect(!region.contains(twoKilometersAway))
}
