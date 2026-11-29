// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes
import Foundation
import Testing

/// Every code is drawn and read back with ZXingReader, the command of zxing-cpp.
@Suite("Scanning", .enabled(if: Scanner.canRun, "Install ZXingReader of zxing-cpp"))
struct ScanningTests {
  /// Some scanners read UPC codes as the EAN-13 number that they are a short form of.
  private static let upcFormats: Set<BarcodeFormat> = [.upcA, .upcE]

  @Test(arguments: BarcodeFormat.allCases.filter { $0 != .none && !upcFormats.contains($0) })
  func `the sample of every format scans`(format: BarcodeFormat) throws {
    let sample = try #require(format.sampleValue)
    #expect(try scan(sample, as: format) == sample)
  }

  @Test(arguments: [
    (BarcodeFormat.upcA, "012345678905", "0012345678905"),
    (.upcA, "123456789012", "0123456789012"), (.upcE, "01234565", "0012345000065"),
    (.upcE, "04252614", "0042100005264"), (.ean13, "0712345678911", "0712345678911"),
  ])
  func `UPC numbers scan in their short or full form`(
    format: BarcodeFormat, value: String, number: String
  ) throws {
    let scanned = try Int(scan(value, as: format))
    #expect(scanned == Int(value) || scanned == Int(number))
  }

  @Test(arguments: [
    (BarcodeFormat.ean13, "5901234123457"), (.ean8, "00123457"),
    (.ean8, "96385074"), (.itf, "0012"), (.itf, "00000000001234567890"), (.itf14, "00012345678905"),
    (.code39, "0012"), (.code39, "AZ-09. $/+%"), (.code93, "0012TEST-. $/+%ABCDEFGHIJKLMN"),
    (.code93, "lower\u{1}~"), (.codabar, "A0012B"), (.codabar, "C12-$:/.+34D"),
  ])
  func `retail and linear codes keep every character`(
    format: BarcodeFormat, value: String
  ) throws {
    #expect(try scan(value, as: format) == value)
  }

  @Test(arguments: [
    "0", "0000012345", "00123", "A0000001", "AB", "a\u{1}", "\u{1}\u{2}\u{1F}", "ab\tCD\n12345678",
    "12345678ab90123456CD", "Z~}|{zZ", "0A1B2C3D4E5F6G7H8I9JKLMNOPQRSTUVWXYZ",
    ##" !"#$%&'()*+,-./:;<=>?@[\]^_`"##, "abcdefghijklmnopqrstuvwxyz",
    String((0..<100).map { String(format: "%02d", $0) }.prefix(34).joined()),
    String((34..<68).map { String(format: "%02d", $0) }.joined()),
    String((68..<100).map { String(format: "%02d", $0) }.joined()),
  ])
  func `Code 128 keeps the characters of all its sets`(value: String) throws {
    #expect(try scan(value, as: .code128) == value)
  }

  @Test(
    arguments: [BarcodeFormat.qrCode, .aztec, .pdf417, .dataMatrix],
    [
      "0000012345", "HELLO WORLD", "Code 2D! a.b, c: {x}", "https://example.com/a?b=c&d=1",
      "\u{1}\t\n\r", "R\u{F8}dgr\u{F8}d med fl\u{F8}de",
      "\u{65E5}\u{672C}\u{8A9E} \u{20AC} \u{1F9FE}",
    ])
  func `matrix codes keep every character`(format: BarcodeFormat, value: String) throws {
    #expect(try scan(value, as: format) == value)
  }

  @Test(
    arguments: [BarcodeFormat.qrCode, .aztec, .pdf417, .dataMatrix],
    ["\u{C6}\u{D8}\u{C5} \u{E6}\u{F8}\u{E5}", "\u{65E5}\u{672C}\u{8A9E} \u{20AC}"])
  func `scanners show text beyond ASCII`(format: BarcodeFormat, value: String) throws {
    #expect(try Scanner.report(on: format.symbol(for: value)).contains("\"\(value)\""))
  }

  /// Longer values use larger symbols, with more versions, layers, modes and blocks.
  @Test(
    arguments: [BarcodeFormat.qrCode, .aztec, .pdf417, .dataMatrix],
    [20, 50, 100, 170, 250, 400, 700, 1000, 1500])
  func `long values scan`(format: BarcodeFormat, length: Int) throws {
    for pattern in ["0149656941", "abc XYZ 019.,;-q7", "\u{E6}a\u{F8}1"] {
      let value = String(pattern.cycled(to: length))
      guard (try? format.validate(value)) != nil else { continue }
      #expect(try scan(value, as: format) == value)
    }
  }

  @Test(arguments: [
    (BarcodeFormat.qrCode, String(repeating: "x", count: 2331)),
    (.dataMatrix, String(repeating: "0", count: 2608)),
    (.dataMatrix, String(repeating: "x", count: 1556)),
  ])
  func `the longest values scan`(format: BarcodeFormat, value: String) throws {
    #expect(try scan(value, as: format) == value)
  }
}

@Test func `the scanner is installed`() {
  #expect(Scanner.canRun, "The scanning tests need ZXingReader of zxing-cpp")
}

private func scan(_ value: String, as format: BarcodeFormat) throws -> String {
  try Scanner.read(format.symbol(for: value))
}

private enum Scanner {
  struct Unreadable: Error, CustomStringConvertible {
    let description: String
  }

  static let canRun =
    (try? run(["-help"])).map { $0.output.contains(Data("ZXingReader".utf8)) } ?? false

  /// The exact content.
  static func read(_ symbol: BarcodeSymbol) throws -> String {
    try scan(symbol, "-bytes")
  }

  /// What the scanner says about the code, with its text in the encoding that the code declares.
  static func report(on symbol: BarcodeSymbol) throws -> String {
    try scan(symbol, "-mode", "plain")
  }

  private static func scan(_ symbol: BarcodeSymbol, _ options: String...) throws -> String {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pgm")
    defer { try? FileManager.default.removeItem(at: file) }
    try image(of: symbol).write(to: file)
    let result = try run(["-single"] + options + [file.path(percentEncoded: false)])
    guard result.status == 0, !result.output.isEmpty,
      let text = String(data: result.output, encoding: .utf8)
    else { throw Unreadable(description: "No scanner reads this code") }
    return text
  }

  /// As black and white pixels, surrounded by nothing but the quiet zone.
  private static func image(of symbol: BarcodeSymbol) -> Data {
    let image = SymbolImage(symbol)
    return Data("P5\n\(image.width) \(image.height)\n255\n".utf8) + image.pixels
  }

  private static func run(_ arguments: [String]) throws -> (status: Int32, output: Data) {
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(filePath: "/usr/bin/env")
    process.arguments = ["ZXingReader"] + arguments
    process.standardOutput = output
    process.standardError = output
    try process.run()
    let data = try output.fileHandleForReading.readToEnd() ?? Data()
    process.waitUntilExit()
    return (process.terminationStatus, data)
  }
}

extension StringProtocol {
  fileprivate func cycled(to length: Int) -> [Character] {
    let characters = Array(self)
    return (0..<length).map { characters[$0 % characters.count] }
  }
}
