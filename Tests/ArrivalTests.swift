// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CoreLocation
import XCTest

/// Moves the phone to a store and away again.
@MainActor
final class ArrivalTests: XCTestCase {
  private let app = XCUIApplication()
  private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
  private let away = CLLocationCoordinate2D(latitude: 55.6600, longitude: 12.5300)
  private let store = CLLocationCoordinate2D(latitude: 55.6786, longitude: 12.5720)
  /// Geofences can take minutes to notice a move.
  private let arrivalTimeout: TimeInterval = 180

  override func setUp() async throws {
    continueAfterFailure = false
    place(at: away)
    app.resetAuthorizationStatus(for: .location)
    app.launchArguments = ["--demo-travel"]
    app.launch()
  }

  override func tearDown() async throws {
    attachScreenIfFailed()
    XCUIDevice.shared.press(.home)
    app.terminate()
    XCUIDevice.shared.location = nil
  }

  func testACardIsNearbyAndOnTheLockScreenOnlyWhileAtTheStore() {
    turnOnAutomaticCards()
    XCTAssertFalse(nearbyCard.exists)
    XCTAssertTrue(look(at: store) { nearbyCard.exists })
    XCTAssertTrue(app.staticTexts["Brutto, Centrum"].exists)
    XCTAssertTrue(findCardOnLockScreen())
    XCUIDevice.shared.press(.home)
    app.activate()
    XCTAssertTrue(look(at: away) { !nearbyCard.exists })
    springboard.openNotificationCenter()
    XCTAssertTrue(lockScreenCard.waitForNonExistence(timeout: 10))
  }

  func testTheCardIsOnTheLockScreenOnlyWhileAtTheStoreWithTheAppClosed() throws {
    // https://github.com/soupglasses/portemone-ios/issues/1
    try XCTSkipIf(
      ProcessInfo.processInfo.environment["CI"] != nil,
      "A simulator on GitHub reports no geofence to a closed app.")
    turnOnAutomaticCards()
    XCUIDevice.shared.press(.home)
    springboard.openNotificationCenter()
    XCTAssertFalse(lockScreenCard.exists)
    move(from: away, to: store)
    XCTAssertTrue(stay(at: store, for: arrivalTimeout) { lockScreenCard.exists })
    move(from: store, to: away)
    XCTAssertTrue(stay(at: away, for: arrivalTimeout) { !lockScreenCard.exists })
  }

  func testTurningOnAtAStorePutsTheCardOnTheLockScreen() {
    turnOnAutomaticCards()
    place(at: store)
    // The demo starts with it off again, and the permissions stay.
    app.terminate()
    app.launch()
    XCTAssertTrue(look(at: store) { nearbyCard.exists })
    tapAutomaticCards()
    XCTAssertTrue(findCardOnLockScreen())
  }

  private var nearbyCard: XCUIElement { app.buttons["nearbyCard"].firstMatch }

  /// The card's Live Activity where the app could start one, and its notification otherwise.
  private var lockScreenCard: XCUIElement {
    springboard.descendants(matching: .any).matching(
      NSPredicate(format: "label CONTAINS %@", "Brutto Minus")
    ).firstMatch
  }

  private func findCardOnLockScreen() -> Bool {
    springboard.openNotificationCenter()
    // Earlier notifications can be below the ones that are new.
    if !lockScreenCard.waitForExistence(timeout: 10) { springboard.swipeUp() }
    return lockScreenCard.waitForExistence(timeout: 10)
  }

  @discardableResult private func tapAutomaticCards() -> XCUIElement {
    let settings = app.buttons["Settings"]
    XCTAssertTrue(settings.waitForExistence(timeout: 10))
    settings.tap()
    let toggle = app.switches.matching(
      NSPredicate(format: "label BEGINSWITH %@", "Automatic cards")
    ).firstMatch
    XCTAssertTrue(toggle.waitForExistence(timeout: 30))
    // A tap in the middle of the row misses the switch.
    toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
    return toggle
  }

  private func turnOnAutomaticCards() {
    let settings = app.buttons["Settings"]
    let toggle = tapAutomaticCards()
    let location = springboard.buttons["Allow While Using App"]
    // Notifications are only asked about once for all tests, as that cannot be reset.
    let notifications = springboard.buttons["Allow"]
    // A simulator that has just started takes minutes to ask the first time.
    for _ in 0..<180 where !notifications.exists && !location.exists {
      RunLoop.current.run(until: .now + 1)
    }
    if notifications.exists { notifications.tap() }
    answer("Allow While Using App")
    answer("Change to Always Allow")
    let isOn = XCTNSPredicateExpectation(
      predicate: NSPredicate(format: "value == '1' AND enabled == true"), object: toggle)
    XCTAssertEqual(XCTWaiter.wait(for: [isOn], timeout: 30), .completed)
    XCTAssertTrue(app.buttons["Open Settings"].waitForNonExistence(timeout: 10))
    app.buttons["Done"].tap()
    XCTAssertTrue(settings.wait(for: \.isHittable, toEqual: true, timeout: 10))
  }

  private func answer(_ label: String) {
    let button = springboard.buttons[label]
    XCTAssertTrue(button.waitForExistence(timeout: 30), label)
    button.tap()
  }

  /// In steps, as a jump is not always noticed. Only one end is within the store's radius.
  private func move(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) {
    let steps = 10
    for step in 1...steps {
      let share = Double(step) / Double(steps)
      place(
        at: CLLocationCoordinate2D(
          latitude: start.latitude + (end.latitude - start.latitude) * share,
          longitude: start.longitude + (end.longitude - start.longitude) * share))
      RunLoop.current.run(until: .now + 1)
    }
  }

  /// Pulls the wallet down, which locates the phone again. An arrival with the app open does not
  /// wait for a geofence.
  private func look(at coordinate: CLLocationCoordinate2D, until isDone: () -> Bool) -> Bool {
    for _ in 0..<4 {
      place(at: coordinate)
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        .press(
          forDuration: 0.1,
          thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)))
      if stay(at: coordinate, for: 20, until: isDone) { return true }
    }
    return false
  }

  /// Reports the place again and again, as the simulator only looks at where it is when told.
  private func stay(
    at coordinate: CLLocationCoordinate2D, for timeout: TimeInterval, until isDone: () -> Bool
  ) -> Bool {
    let deadline = Date.now + timeout
    while Date.now < deadline {
      if isDone() { return true }
      place(at: coordinate)
      RunLoop.current.run(until: .now + 1)
    }
    return isDone()
  }

  private func place(at coordinate: CLLocationCoordinate2D) {
    XCUIDevice.shared.location = XCUILocation(
      location: CLLocation(
        coordinate: coordinate, altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5,
        timestamp: .now))
  }
}
