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
    XCUIDevice.shared.appearance = .light
  }

  func testScreenshots() {
    app.launchArguments = ["--demo"]
    app.launch()
    let nearby = app.buttons["nearbyCard"].firstMatch
    XCTAssertTrue(nearby.waitForExistence(timeout: 10))
    keepScreenshot("wallet")

    nearby.tap()
    XCTAssertTrue(app.otherElements["pass"].waitForExistence(timeout: 5))
    keepScreenshot("card")

    app.buttons["More"].tap()
    app.buttons["Show on Lock Screen"].tap()
    XCTAssertTrue(app.otherElements["pass"].waitForExistence(timeout: 5))
    springboard.openNotificationCenter()
    keepScreenshot("lock-screen")
    XCUIDevice.shared.press(.home)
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
