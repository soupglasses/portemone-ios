// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import XCTest

extension XCUIApplication {
  func button(containing label: String) -> XCUIElement {
    buttons.containing(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
  }

  /// Pulls down from the top, which on the Lock Screen shows its content.
  func openNotificationCenter() {
    coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0))
      .press(
        forDuration: 0.1,
        thenDragTo: coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.9)))
  }
}

extension XCTestCase {
  /// Keeps what the screen showed, which the result of a failed test is otherwise saved without.
  @MainActor func attachScreenIfFailed() {
    guard let testRun, testRun.totalFailureCount > 0 else { return }
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
