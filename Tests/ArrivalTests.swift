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
    XCUIDevice.shared.press(.home)
    app.terminate()
    XCUIDevice.shared.location = nil
  }

  func testACardIsNearbyOnlyWhileAtItsStore() {
    turnOnAutomaticCards()
    XCTAssertFalse(nearbyCard.exists)
    move(from: away, to: store)
    XCTAssertTrue(nearbyCard.waitForExistence(timeout: arrivalTimeout))
    XCTAssertTrue(app.staticTexts["Brutto, Centrum"].exists)
    move(from: store, to: away)
    XCTAssertTrue(nearbyCard.waitForNonExistence(timeout: arrivalTimeout))
  }

  func testTheNotificationStaysOnlyWhileAtTheStore() {
    turnOnAutomaticCards()
    XCUIDevice.shared.press(.home)
    springboard.openNotificationCenter()
    XCTAssertFalse(notification.exists)
    move(from: away, to: store)
    XCTAssertTrue(notification.waitForExistence(timeout: arrivalTimeout))
    move(from: store, to: away)
    XCTAssertTrue(notification.waitForNonExistence(timeout: arrivalTimeout))
  }

  func testArrivingWithTheAppOpenLeavesANotification() {
    turnOnAutomaticCards()
    move(from: away, to: store)
    XCTAssertTrue(nearbyCard.waitForExistence(timeout: arrivalTimeout))
    springboard.openNotificationCenter()
    // Earlier notifications can be below the ones that are new.
    if !notification.waitForExistence(timeout: 10) { springboard.swipeUp() }
    XCTAssertTrue(notification.waitForExistence(timeout: 10))
    move(from: store, to: away)
    XCTAssertTrue(notification.waitForNonExistence(timeout: arrivalTimeout))
  }

  func testTurningOnAtAStoreLeavesANotification() {
    turnOnAutomaticCards()
    place(at: store)
    // The demo starts with it off again, and the permissions stay.
    app.terminate()
    app.launch()
    XCTAssertTrue(nearbyCard.waitForExistence(timeout: arrivalTimeout))
    tapAutomaticCards()
    springboard.openNotificationCenter()
    if !notification.waitForExistence(timeout: 10) { springboard.swipeUp() }
    XCTAssertTrue(notification.waitForExistence(timeout: 10))
  }

  private var nearbyCard: XCUIElement { app.buttons["nearbyCard"].firstMatch }

  private var notification: XCUIElement {
    springboard.descendants(matching: .any).matching(
      NSPredicate(format: "label CONTAINS %@", "Tap to show your card at Brutto, Centrum")
    ).firstMatch
  }

  @discardableResult private func tapAutomaticCards() -> XCUIElement {
    let settings = app.buttons["Settings"]
    XCTAssertTrue(settings.waitForExistence(timeout: 10))
    settings.tap()
    let toggle = app.switches.matching(
      NSPredicate(format: "label BEGINSWITH %@", "Automatic cards")
    ).firstMatch
    XCTAssertTrue(toggle.waitForExistence(timeout: 10))
    // A tap in the middle of the row misses the switch.
    toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
    return toggle
  }

  private func turnOnAutomaticCards() {
    let settings = app.buttons["Settings"]
    let toggle = tapAutomaticCards()
    // Only asked once for all tests, as it cannot be reset.
    let notifications = springboard.buttons["Allow"]
    if notifications.waitForExistence(timeout: 10) { notifications.tap() }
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

  private func place(at coordinate: CLLocationCoordinate2D) {
    XCUIDevice.shared.location = XCUILocation(
      location: CLLocation(
        coordinate: coordinate, altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5,
        timestamp: .now))
  }
}
