// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import XCTest

/// Takes the README's screenshots, which `scripts/export-readme-screenshots.sh` exports.
@MainActor
final class ReadmeScreenshotTests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws {
    continueAfterFailure = false
    XCUIDevice.shared.appearance = .light
  }

  func testWallet() {
    app.launchArguments = ["--demo"]
    app.launch()
    XCTAssertTrue(app.buttons["nearbyCard"].firstMatch.waitForExistence(timeout: 10))
    keepScreenshot("wallet")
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
