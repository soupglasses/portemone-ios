// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Foundation
import Geofencing
import Testing

private let origin = Coordinate(latitude: 0, longitude: 0)
private let metersPerDegree = Double.pi * 6_371_000 / 180

private func store(_ id: String, meters: Double, radius: Double = 200) -> StoreCircle {
  StoreCircle(
    id: id, center: Coordinate(latitude: 0, longitude: meters / metersPerDegree), radius: radius)
}

@Test func `nearest stores fill the limit`() {
  let catalog = (1...250).map { store("\($0)", meters: Double($0) * 1_000) }
  let region = MonitoredRegion(around: origin, from: catalog.reversed())
  #expect(region.stores.map(\.id) == (1...19).map(String.init))
}

@Test func `region ends halfway to the next unmonitored boundary`() throws {
  let catalog = (1...30).map { store("\($0)", meters: Double($0) * 1_000) }
  let region = MonitoredRegion(around: origin, from: catalog)
  #expect(abs(try #require(region.radius) - (20_000 - 200) / 2) < 1)
  #expect(region.isLimitedByDensity)
}

@Test func `a wallet within the limit is monitored whole, however far its stores are`() {
  let distant = (0..<20).map { store("\($0)", meters: 800_000 + Double($0) * 100) }
  for catalog in [[], distant, [store("near", meters: 500)]] {
    let region = MonitoredRegion(around: origin, from: catalog)
    #expect(region.stores.count == catalog.count)
    #expect(region.radius == nil)
    #expect(region.contains(Coordinate(latitude: 50, longitude: 100)))
    #expect(!region.isLimitedByDensity)
  }
}

@Test func `the region is as wide as the way to distant stores allows`() throws {
  let distant = (0..<79).map { store("\($0)", meters: 800_000 + Double($0) * 100) }
  let region = MonitoredRegion(around: origin, from: distant)
  #expect(abs(try #require(region.radius) - (801_900 - 200) / 2) < 1)
  #expect(!region.isLimitedByDensity)
  #expect(MonitoredRegion(around: origin, maximumRadius: 90_000, from: distant).radius == 90_000)
}

/// Two cities with more stores than can be monitored at once, 800 km apart.
private let twoCities =
  (0..<30).map { store("home\($0)", meters: Double($0) * 300) }
  + (0..<25).map { store("abroad\($0)", meters: 800_000 + Double($0) * 300) }

/// Follows the positions as the app does: it only learns of one when the region is left.
/// Returns how often that happened.
private func travel(_ positions: some Sequence<Double>, among catalog: [StoreCircle]) -> Int {
  var region = MonitoredRegion(around: origin, from: catalog)
  var wakes = 0
  for meters in positions {
    let position = Coordinate(latitude: 0, longitude: meters / metersPerDegree)
    if !region.contains(position) {
      region = MonitoredRegion(around: position, from: catalog)
      wakes += 1
    }
    for candidate in catalog where position.distance(to: candidate.center) <= candidate.radius {
      #expect(region.stores.contains(candidate))
    }
  }
  return wakes
}

@Test func `a long drive wakes the app a few times, and reaches every store while it is monitored`()
{
  let drive = stride(from: 0.0, through: 808_000, by: 50)
  let wakes = travel(drive, among: twoCities)
  // A circle of 25 km would be left more than 30 times.
  #expect(wakes < 45)
  let outsideTheCities = travel(drive.filter { (20_000...790_000).contains($0) }, among: twoCities)
  #expect(outsideTheCities < 15)
}

@Test func `a flight is one move, and lands among monitored stores`() {
  #expect(travel([0, 803_000], among: twoCities) == 1)
}

@Test func `a coarse position is enough far from every store`() {
  let far = MonitoredRegion(around: origin, from: [store("far", meters: 50_000)])
  #expect(far.isCertain(within: 1_000))
  let near = MonitoredRegion(around: origin, from: [store("near", meters: 900)])
  #expect(!near.isCertain(within: 1_000))
  let crowded = MonitoredRegion(
    around: origin, from: (1...30).map { store("\($0)", meters: 5_000 + Double($0) * 100) })
  #expect(!crowded.isCertain(within: 2_000))
  #expect(crowded.isCertain(within: 1_000))
}

@Test func `a map shows the stores that are near, and not those of another country`() {
  let near = [store("a", meters: 2_000), store("b", meters: 6_000)]
  #expect(abs(origin.mapRadius(fitting: near + [store("far", meters: 800_000)]) - 6_200) < 1)
  #expect(origin.mapRadius(fitting: [store("here", meters: 0)]) == 500)
  #expect(origin.mapRadius(fitting: [store("far", meters: 800_000)]) == 15_000)
}

@Test(arguments: [0.0, 45, 90, 135, 180, 225, 270, 315])
func `travelling in any direction reaches every store while it is monitored`(degrees: Double) {
  func position(_ east: Double, _ north: Double) -> Coordinate {
    Coordinate(latitude: north / metersPerDegree, longitude: east / metersPerDegree)
  }
  let catalog = (-30...30).flatMap { x in
    (-30...30).map { y in
      StoreCircle(
        id: "\(x),\(y)", center: position(Double(x) * 1_500, Double(y) * 1_500), radius: 200)
    }
  }
  let angle = degrees * .pi / 180
  var region = MonitoredRegion(around: origin, from: catalog)
  var reached = 0
  for meters in stride(from: 0.0, through: 30_000, by: 50) {
    let position = position(cos(angle) * meters, sin(angle) * meters)
    if !region.contains(position) {
      region = MonitoredRegion(around: position, from: catalog)
    }
    for candidate in catalog where position.distance(to: candidate.center) <= candidate.radius {
      #expect(region.stores.contains(candidate))
      reached += 1
    }
  }
  #expect(reached > 0)
}

@Test func `enclosing large circle outranks closer centers`() {
  let small = (1...30).map { store("small\($0)", meters: 1_000 + Double($0) * 10, radius: 100) }
  let enclosing = store("enclosing", meters: 5_000, radius: 10_000)
  #expect(MonitoredRegion(around: origin, from: small + [enclosing]).stores.first == enclosing)
}

@Test func `duplicates use one slot`() {
  let one = store("one", meters: 100)
  let region = MonitoredRegion(around: origin, from: Array(repeating: one, count: 100))
  #expect(region.stores == [one])
  #expect(region.radius == nil)
}

@Test func `proximity works across the date line`() {
  let position = Coordinate(latitude: 0, longitude: 179.99)
  #expect(abs(position.distance(to: Coordinate(latitude: 0, longitude: -179.99)) - 2_224) < 2)
}

@Test func `frequent moves in a dense area raise pressure and age out`() {
  let dense = MonitoredRegion(
    around: origin, from: (1...100).map { store("\($0)", meters: Double($0) * 50) })
  let start = Date(timeIntervalSince1970: 0)
  var pressure = RegionPressure()
  for hour in 0..<3 { pressure.recordExit(of: dense, at: start + Double(hour) * 3_600) }
  #expect(!pressure.isHigh(at: start + 3 * 3_600))
  pressure.recordExit(of: dense, at: start + 3 * 3_600)
  #expect(pressure.isHigh(at: start + 3 * 3_600))
  #expect(!pressure.isHigh(at: start + 24 * 3_600))
}

@Test func `long journeys through sparse areas add no pressure`() {
  let sparse = MonitoredRegion(
    around: origin, from: (0..<30).map { store("\($0)", meters: 400_000 + Double($0)) })
  let start = Date(timeIntervalSince1970: 0)
  var pressure = RegionPressure()
  for hour in 0..<10 { pressure.recordExit(of: sparse, at: start + Double(hour) * 3_600) }
  #expect(!pressure.isHigh(at: start + 10 * 3_600))
}
