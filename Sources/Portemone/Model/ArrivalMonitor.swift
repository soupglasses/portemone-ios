// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Cards
import CoreLocation
import Geofencing
import Observation
import UIKit

/// Watches the stores around the phone and shows the card of the store it is at.
@Observable
final class ArrivalMonitor {
  enum Status {
    case off, turningOn, on, turningOff
  }

  struct LocationNotFound: Error {}

  enum Key {
    static let enabled = "automaticCards"
    static let inside = "insideStores"
    static let region = "monitoredRegion"
    static let pressure = "regionPressure"
  }

  private static let monitorName = "stores"

  private(set) var status = Status.off
  private(set) var inside: Set<Store.ID> = []
  private var pressure = RegionPressure()
  private(set) var authorization = CLLocationManager().authorizationStatus
  private(set) var isPrecise = CLLocationManager().accuracyAuthorization == .fullAccuracy
  @ObservationIgnored var onChange: () -> Void = {}

  @ObservationIgnored private var cards: [Card] = []
  @ObservationIgnored private var region: MonitoredRegion?
  @ObservationIgnored private var lastFix: LocationFix?
  /// When each store was last reached or left.
  @ObservationIgnored private var storeEvents: [Store.ID: Date] = [:]
  /// Core Location allows one monitor of a name at a time, so it stays open once it is.
  @ObservationIgnored private var opening: Task<CLMonitor, Never>?
  @ObservationIgnored private var session: CLServiceSession?
  @ObservationIgnored private var events: Task<Void, Never>?
  @ObservationIgnored private var lastChange: Task<Void, Never>?
  @ObservationIgnored private var lastNotification: Task<Void, Never>?
  @ObservationIgnored private var isPushing = false
  @ObservationIgnored private let manager = CLLocationManager()
  private let defaults: UserDefaults
  private let notifier: CardNotifier

  init(defaults: UserDefaults, notifier: CardNotifier) {
    self.defaults = defaults
    self.notifier = notifier
  }

  /// Call at launch, as Core Location only delivers to an app that holds its session from the start.
  func restore() {
    notifier.registerCategory()
    status = defaults.bool(forKey: Key.enabled) ? .on : .off
    inside = Set(defaults.stringArray(forKey: Key.inside) ?? [])
    region = defaults.decoded(forKey: Key.region)
    pressure = defaults.decoded(forKey: Key.pressure) ?? RegionPressure()
    if isWatching { session = CLServiceSession(authorization: .always) }
  }

  /// Where the phone is, as long as that is recent enough to rank stores by.
  var position: Coordinate? {
    lastFix.flatMap { $0.isUsable(at: .now) ? $0.coordinate : nil }
  }

  /// Where the phone was last seen, however long ago. Enough to choose what a map shows.
  var lastKnownPosition: Coordinate? {
    manager.location.flatMap(LocationFix.init)?.coordinate
  }

  var canMonitor: Bool { authorization == .authorizedAlways && isPrecise }
  var isUnderHighPressure: Bool { pressure.isHigh(at: .now) }
  var isWatching: Bool { status == .on || status == .turningOn }

  /// Call once the cards are known, also in the background, and again to recover from an error.
  func resume() async {
    readAuthorization()
    // Turning on asks for Always itself, once While Using is decided.
    guard status == .on else { return }
    // A session taken over from an earlier launch may lack Always access, which only a new one gets.
    if session == nil || UIApplication.shared.applicationState == .active {
      let previous = session
      session = CLServiceSession(authorization: .always)
      previous?.invalidate()
    }
    await readEvents()
  }

  private func readEvents() async {
    let monitor = await openMonitor()
    guard events == nil else { return }
    events = Task { [weak self] in
      do {
        for try await event in await monitor.events {
          if event.isSuspension { Diagnostics.record("Monitoring paused") }
          // An event that repeats the recorded state only brings diagnostics.
          let record = await monitor.record(for: event.identifier)
          if event.state == record?.lastEvent.state { continue }
          switch event.state {
          case .satisfied: await self?.handle(event.identifier, isInside: true, at: event.date)
          case .unsatisfied: await self?.handle(event.identifier, isInside: false, at: event.date)
          // Not knowing is no reason to take a card away.
          case .unknown, .unmonitored: break
          @unknown default: break
          }
        }
        Diagnostics.record("Monitoring ended")
      } catch {
        Diagnostics.record(
          "Monitoring failed: \((error as NSError).domain) \((error as NSError).code)")
      }
      self?.events = nil
    }
  }

  /// Returns once the stores are being watched, or will be as soon as the person allows it.
  func turnOn() async throws(LocationNotFound) {
    guard status == .off else { return }
    status = .turningOn
    await notifier.requestAuthorization()
    // iOS only asks for Always at once when the app already has While Using.
    requestWhenInUse()
    let whenInUse = CLServiceSession(authorization: .whenInUse)
    await decision(of: whenInUse)
    whenInUse.invalidate()
    manager.requestAlwaysAuthorization()
    let always = CLServiceSession(authorization: .always)
    session = always
    readAuthorization()
    await readEvents()
    if !canMonitor { await decision(of: always) }
    if canMonitor {
      let before = inside
      await refresh()
      guard region != nil else {
        await stop()
        throw LocationNotFound()
      }
      // A store reached before this was turned on is no change to notify of.
      if inside == before { await showNotification() }
    }
    status = .on
    defaults.set(true, forKey: Key.enabled)
  }

  /// Returns once nothing is being watched.
  func turnOff() async {
    guard status == .on else { return }
    await stop()
  }

  /// Whether the whole iPhone has Location Services on. Core Location may block while it answers.
  @concurrent nonisolated static func areLocationServicesOn() async -> Bool {
    CLLocationManager.locationServicesEnabled()
  }

  private func stop() async {
    status = .turningOff
    defaults.set(false, forKey: Key.enabled)
    await changeMonitor { monitor in
      for identifier in await monitor.identifiers { await monitor.remove(identifier) }
    }
    session?.invalidate()
    session = nil
    region = nil
    defaults.removeObject(forKey: Key.region)
    await setInside([])
    status = .off
  }

  /// Asks the first time, for the map and for what is nearby while the app is open.
  func requestWhenInUse() {
    if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
  }

  func readAuthorization() {
    authorization = manager.authorizationStatus
    isPrecise = manager.accuracyAuthorization == .fullAccuracy
  }

  func update(cards: [Card]) async {
    let before = nearby
    self.cards = cards
    let existing = Set(stores.map(\.id))
    await setInside(inside.intersection(existing), from: before)
    await changeNotification { [self] in
      if isWatching, let card = nearby.first { await notifier.update(card) }
    }
    guard let anchor = region?.anchor ?? position else {
      // The first store is only watched once the phone has been located.
      if status == .on, !stores.isEmpty { Task { await refresh() } }
      return
    }
    await monitorRegion(around: anchor)
  }

  func refresh() async {
    readAuthorization()
    guard isLocationAllowed else {
      // Nothing would notice that the store was left.
      await setInside([])
      return
    }
    // Locating the phone can take longer than the app stays open.
    await showActivity()
    guard let fix = await currentFix() else { return }
    lastFix = fix
    await setInside(inside.updated(with: fix, stores: stores, events: storeEvents, at: .now))
    await monitorRegion(around: fix.coordinate, accuracy: fix.accuracy)
    await showNotification(isQuiet: true)
    await showActivity()
  }

  private var stores: [Store] {
    cards.filter { $0.isUsable(at: .now) }.flatMap(\.stores)
  }

  private func handle(_ identifier: String, isInside: Bool, at date: Date) async {
    guard isWatching else { return }
    if identifier == MonitoredRegion.circleID {
      if !isInside {
        Diagnostics.record("Left the region")
        await leftRegion()
      }
      return
    }
    storeEvents[identifier] = date
    // A state may be reported again without a crossing.
    guard inside.contains(identifier) != isInside else { return }
    Diagnostics.record(isInside ? "Reached a store" : "Left a store")
    if isInside {
      // The notification stands in for the Live Activity, so that one is tried first.
      await setInside(inside.union([identifier]), isNotifying: false)
      await showActivity()
      await showNotification()
    } else {
      await setInside(inside.subtracting([identifier]))
    }
  }

  /// An exit is reported once, so the region is watched again before waiting for a better location.
  private func leftRegion() async {
    let task = BackgroundTask()
    await changeMonitor { await $0.remove(MonitoredRegion.circleID) }
    if let fix = manager.location.flatMap(LocationFix.init),
      region?.contains(fix.coordinate) != true
    {
      lastFix = fix
      await monitorRegion(around: fix.coordinate, accuracy: fix.accuracy)
      // On a journey far from every store, this position is all there is to learn.
      if fix.isUsable(at: .now), region?.isCertain(within: fix.accuracy) == true {
        task.end()
        return
      }
    } else if let region {
      await monitorRegion(around: region.anchor)
    }
    // Arrivals that come meanwhile do not wait for it.
    Task {
      await refresh()
      task.end()
    }
  }

  private func openMonitor() async -> CLMonitor {
    let task = opening ?? Task { await CLMonitor(Self.monitorName) }
    opening = task
    return await task.value
  }

  /// Runs changes one after another, so that turning off cannot overtake a region being set up.
  private func changeMonitor(_ change: @escaping (CLMonitor) async -> Void) async {
    let previous = lastChange
    let task = Task {
      await previous?.value
      await change(await openMonitor())
    }
    lastChange = task
    await task.value
  }

  private func monitorRegion(around anchor: Coordinate, accuracy: Double = 0) async {
    guard isWatching else { return }
    await changeMonitor { [self] monitor in
      guard isWatching else { return }
      let widest = manager.maximumRegionMonitoringDistance
      let next = MonitoredRegion(
        around: anchor, accuracy: accuracy, maximumRadius: widest > 0 ? widest : .infinity,
        from: stores.map(\.circle))
      var records: [MonitorRecord] = []
      for identifier in await monitor.identifiers {
        records.append(MonitorRecord(id: identifier, await monitor.record(for: identifier)))
      }
      let changes = next.changes(from: records, inside: inside)
      for identifier in changes.remove { await monitor.remove(identifier) }
      for (circle, isInside) in changes.add {
        await monitor.add(
          CLMonitor.CircularGeographicCondition(
            center: CLLocationCoordinate2D(circle.center), radius: circle.radius),
          identifier: circle.id, assuming: isInside ? .satisfied : .unsatisfied)
      }
      if let region, !region.contains(anchor) {
        pressure.recordExit(of: region, at: .now)
        defaults.encode(pressure, forKey: Key.pressure)
      }
      region = next
      defaults.encode(next, forKey: Key.region)
      // Nothing would notice that a store no longer watched was left.
      await setInside(inside.intersection(next.stores.map(\.id)))
    }
  }

  private var nearby: [WalletSections.NearbyCard] {
    WalletSections(cards: cards, inside: inside, position: position, at: .now).nearby
  }

  private func setInside(
    _ updated: Set<Store.ID>, from previous: [WalletSections.NearbyCard]? = nil,
    isNotifying: Bool = true
  ) async {
    guard updated != inside else { return }
    let before = Set((previous ?? nearby).map(\.id))
    inside = updated
    defaults.set(updated.sorted(), forKey: Key.inside)
    onChange()
    let left = before.subtracting(nearby.map(\.id))
    await CardActivities().end { left.contains($0) }
    if isNotifying { await showNotification() }
  }

  /// A card stays while its store is near, also when the person clears it. The notification stands
  /// in for the Live Activity, so it waits for a push that may still start one.
  func showNotification(isQuiet: Bool = false) async {
    await changeNotification { [self] in
      let card = isWatching && !CardActivities.isShowing ? nearby.first : nil
      if card != nil, isPushing { return }
      await notifier.show(card, isQuiet: isQuiet)
    }
  }

  /// Runs changes one after another, so that an earlier one cannot bring back what a later one removed.
  private func changeNotification(_ change: @escaping () async -> Void) async {
    let previous = lastNotification
    let task = Task {
      await previous?.value
      await change()
    }
    lastNotification = task
    await task.value
  }

  /// A push can start a card's Live Activity after its store was left.
  func endUnlessNearby(_ card: Card.ID) async {
    if !nearby.contains(where: { $0.id == card }) { await CardActivities().end { $0 == card } }
  }

  /// Only the foreground may start a Live Activity, and one that is there may be the person's choice.
  private func showActivity() async {
    guard isWatching, canMonitor, !CardActivities.isShowing, let card = nearby.first?.card
    else { return }
    guard UIApplication.shared.applicationState != .background else {
      // The Live Activity takes a moment to arrive, and another push would start another one.
      guard !isPushing, CardActivities.areAllowed, CardPush.canStart else { return }
      isPushing = true
      // Arrivals and departures that come meanwhile do not wait for it.
      Task {
        let task = BackgroundTask()
        // iOS does not always wake a suspended app to fill in the card, so this waits for it.
        if await CardPush().start(card) {
          let deadline = ContinuousClock.now + .seconds(20)
          while !CardActivities.isShowing, .now < deadline {
            try? await Task.sleep(for: .milliseconds(500))
          }
          await CardActivities().update(cards: cards)
          await endUnlessNearby(card.id)
        }
        isPushing = false
        Diagnostics.record(
          CardActivities.isShowing ? "Live Activity arrived" : "Live Activity did not arrive")
        await showNotification()
        task.end()
      }
      return
    }
    // Best effort: the notification shows the card when this fails.
    try? await CardActivities().show(card)
    // The store may have been left meanwhile.
    if !nearby.contains(where: { $0.id == card.id }) {
      await CardActivities().end { $0 == card.id }
    }
    await showNotification()
  }

  var isLocationAllowed: Bool {
    authorization == .authorizedAlways || authorization == .authorizedWhenInUse
  }

  /// Waits while the person is being asked.
  private func decision(of session: CLServiceSession) async {
    do {
      for try await diagnostic in session.diagnostics
      where !diagnostic.authorizationRequestInProgress
        && manager.authorizationStatus != .notDetermined
      {
        break
      }
    } catch {}
    readAuthorization()
  }

  private func currentFix() async -> LocationFix? {
    let precise = await withTaskGroup { group in
      group.addTask { await Self.preciseFix() }
      group.addTask {
        try? await Task.sleep(for: .seconds(15))
        return nil
      }
      defer { group.cancelAll() }
      return await group.next() ?? nil
    }
    return precise ?? recentFix
  }

  /// An old fix would move the watched region away from the phone.
  private var recentFix: LocationFix? {
    manager.location.flatMap(LocationFix.init).flatMap { $0.isUsable(at: .now) ? $0 : nil }
  }

  @concurrent private nonisolated static func preciseFix() async -> LocationFix? {
    do {
      for try await update in CLLocationUpdate.liveUpdates() {
        guard let location = update.location, -location.timestamp.timeIntervalSinceNow < 30,
          let fix = LocationFix(location), fix.accuracy <= 100
        else { continue }
        return fix
      }
    } catch {}
    return nil
  }
}

extension LocationFix {
  /// Nil when Core Location marks the location as invalid.
  fileprivate nonisolated init?(_ location: CLLocation) {
    guard location.horizontalAccuracy >= 0 else { return nil }
    self.init(
      coordinate: Coordinate(
        latitude: location.coordinate.latitude, longitude: location.coordinate.longitude),
      accuracy: location.horizontalAccuracy, date: location.timestamp)
  }
}

/// Time to finish in the background, which iOS ends the app for overrunning.
private final class BackgroundTask {
  private var id = UIBackgroundTaskIdentifier.invalid

  init() {
    id = UIApplication.shared.beginBackgroundTask { [weak self] in self?.end() }
  }

  func end() {
    guard id != .invalid else { return }
    UIApplication.shared.endBackgroundTask(id)
    id = .invalid
  }
}

extension CLMonitor.Event {
  fileprivate nonisolated var isSuspension: Bool {
    insufficientlyInUse || authorizationDenied || authorizationDeniedGlobally
      || authorizationRestricted || accuracyLimited
  }
}

extension MonitorRecord {
  fileprivate init(id: String, _ record: CLMonitor.Record?) {
    let condition = record?.condition as? CLMonitor.CircularGeographicCondition
    let isInside: Bool? =
      switch record?.lastEvent.state {
      case .satisfied: true
      case .unsatisfied: false
      default: nil
      }
    self.init(
      id: id,
      circle: condition.map {
        StoreCircle(id: id, center: Coordinate($0.center), radius: $0.radius)
      },
      isInside: isInside)
  }
}

extension UserDefaults {
  fileprivate func decoded<Value: Decodable>(forKey key: String) -> Value? {
    data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
  }

  fileprivate func encode(_ value: some Encodable, forKey key: String) {
    set(try? JSONEncoder().encode(value), forKey: key)
  }
}
