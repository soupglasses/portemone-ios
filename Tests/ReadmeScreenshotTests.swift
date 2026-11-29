// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import XCTest

/// Takes the README's screenshots, which `scripts/export-readme-screenshots.sh` exports.
@MainActor
final class ReadmeScreenshotTests: XCTestCase {
  private let app = XCUIApplication()
  private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  override func setUp() async throws {
    continueAfterFailure = false
  }

  override func tearDown() async throws {
    XCUIDevice.shared.appearance = .light
  }

  func testLight() { takeScreenshots(in: .light, named: "light") }

  func testDark() { takeScreenshots(in: .dark, named: "dark") }

  private func takeScreenshots(in appearance: XCUIDevice.Appearance, named theme: String) {
    XCUIDevice.shared.appearance = appearance
    app.launchArguments = ["--demo"]
    app.launch()
    let nearby = app.buttons["nearbyCard"].firstMatch
    XCTAssertTrue(nearby.waitForExistence(timeout: 10))
    keepScreenshot("\(theme)-wallet")

    nearby.tap()
    XCTAssertTrue(app.otherElements["pass"].waitForExistence(timeout: 5))
    keepScreenshot("\(theme)-card")

    app.buttons["More"].tap()
    app.buttons["Show on Lock Screen"].tap()
    XCTAssertTrue(app.otherElements["pass"].waitForExistence(timeout: 5))
    springboard.openNotificationCenter()
    keepScreenshot("\(theme)-lock-screen")
    XCUIDevice.shared.press(.home)

    app.terminate()
    app.launch()
    let furniture = app.button(containing: "Flatpack Family")
    XCTAssertTrue(furniture.waitForExistence(timeout: 10))
    furniture.tap()
    XCTAssertTrue(app.otherElements["pass"].waitForExistence(timeout: 5))
    keepScreenshot("\(theme)-code-128")
  }

  private func keepScreenshot(_ name: String) {
    // Animations have ended by then.
    RunLoop.current.run(until: .now + 2)
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
