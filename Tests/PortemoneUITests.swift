// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CoreML
import Vision
import XCTest

@MainActor
final class PortemoneUITests: XCTestCase {
  private let app = XCUIApplication()

  override func setUp() async throws {
    continueAfterFailure = false
  }

  func testTheNearbyCardScansBeforeAndAfterOpeningIt() throws {
    launch("--demo")
    let nearby = app.buttons["nearbyCard"].firstMatch
    XCTAssertTrue(nearby.waitForExistence(timeout: 10))
    XCTAssertEqual(try codesOnScreen(), ["001234567890"])
    nearby.tap()
    XCTAssertTrue(app.otherElements["pass"].waitForExistence(timeout: 5))
    XCTAssertEqual(try codesOnScreen(), ["001234567890"])
  }

  func testSwipingShowsOnlyTheNextCardsCode() throws {
    launch("--demo")
    let nearby = app.buttons["nearbyCard"].firstMatch
    XCTAssertTrue(nearby.waitForExistence(timeout: 10))
    nearby.swipeLeft()
    XCTAssertTrue(app.staticTexts["Tudsen, Havnen"].waitForExistence(timeout: 5))
    XCTAssertEqual(try codesOnScreen(), ["5901234123457"])
  }

  func testAnotherCardOpensToItsCode() throws {
    launch("--demo")
    let card = app.button(containing: "Flatpack Family")
    XCTAssertTrue(card.waitForExistence(timeout: 10))
    card.tap()
    XCTAssertTrue(app.otherElements["pass"].waitForExistence(timeout: 5))
    XCTAssertEqual(try codesOnScreen(), ["FLAT-0000-0042"])
  }

  func testACodeThatDoesNotFitIsExplainedAndFixed() throws {
    launch("--demo-empty")
    app.buttons["Add a card"].firstMatch.tap()
    fill("Issuer", with: "Corner Shop")
    fill("Label", with: "Member")
    app.buttons["Code format"].firstMatch.tap()
    let code39 = app.button(containing: "Code 39")
    scroll(to: code39)
    code39.tap()
    fill("Code value", with: "abc-123")
    XCTAssertTrue(app.staticTexts["fieldProblem"].waitForExistence(timeout: 5))
    app.buttons["correctCode"].tap()
    XCTAssertTrue(app.staticTexts["fieldProblem"].waitForNonExistence(timeout: 5))
    app.buttons["Save"].tap()
    let card = app.button(containing: "Corner Shop Member")
    XCTAssertTrue(card.waitForExistence(timeout: 10))
    card.tap()
    XCTAssertTrue(app.otherElements["pass"].waitForExistence(timeout: 5))
    XCTAssertEqual(try codesOnScreen(), ["ABC-123"])
  }

  func testSavingAnEmptyCardSaysWhatIsMissing() {
    launch("--demo-empty")
    app.buttons["Add a card"].firstMatch.tap()
    app.buttons["Save"].tap()
    XCTAssertTrue(app.staticTexts["fieldProblem"].firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Save"].exists)
  }

  func testDeletingACardRemovesIt() {
    launch("--demo")
    let card = app.button(containing: "Blankas Club")
    XCTAssertTrue(card.waitForExistence(timeout: 10))
    card.tap()
    app.buttons["More"].tap()
    app.buttons["Delete card"].tap()
    app.buttons["Delete"].tap()
    XCTAssertTrue(card.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.buttons["nearbyCard"].firstMatch.waitForExistence(timeout: 5))
  }

  func testTheApacheLicenseCanBeRead() {
    launch("--demo-empty")
    app.buttons["Settings"].tap()
    let licenses = app.buttons["Open source licenses"]
    scroll(to: licenses)
    licenses.tap()
    app.buttons["Apache License, Version 2.0"].tap()
    let text = app.staticTexts.containing(
      NSPredicate(format: "label CONTAINS %@", "TERMS AND CONDITIONS")
    ).firstMatch
    XCTAssertTrue(text.waitForExistence(timeout: 5))
  }

  func testTheWalletIsAccessible() throws {
    launch("--demo")
    XCTAssertTrue(app.buttons["nearbyCard"].firstMatch.waitForExistence(timeout: 10))
    // The Lock Screen's card keeps its fixed type size, and brands choose their own colors.
    try app.performAccessibilityAudit(
      for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait])
  }

  private func launch(_ argument: String) {
    app.launchArguments = [argument]
    app.launch()
  }

  private func scroll(to element: XCUIElement) {
    for _ in 0..<10 where !element.isHittable { app.swipeUp() }
    XCTAssertTrue(element.isHittable)
  }

  private func fill(_ field: String, with text: String) {
    let field = app.textFields[field]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    field.tap()
    field.typeText(text)
  }

  /// What a scanner pointed at the screen reads, once it has stopped moving.
  private func codesOnScreen() throws -> [String] {
    var last: [String] = []
    for _ in 0..<10 {
      let request = VNDetectBarcodesRequest()
      // A simulator on a virtual Mac, as GitHub's, only runs Vision on the processor.
      let processor = try request.supportedComputeStageDevices[.main]?.first {
        if case .cpu = $0 { true } else { false }
      }
      if let processor { request.setComputeDevice(processor, for: .main) }
      let screenshot = XCUIScreen.main.screenshot().pngRepresentation
      try VNImageRequestHandler(data: screenshot).perform([request])
      let codes = (request.results ?? []).compactMap(\.payloadStringValue)
      if !codes.isEmpty, codes == last { return codes }
      last = codes
      RunLoop.current.run(until: .now + 0.5)
    }
    return last
  }
}
