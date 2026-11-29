// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes
import Cards
import Foundation
import Geofencing
import Testing

private typealias JSON = [String: any Sendable]

private func pass(style: String = "storeCard", format: String = "PKBarcodeFormatQR") -> JSON {
  [
    "formatVersion": 1, "organizationName": "Example", "description": "Rewards",
    "logoText": "My membership", "passTypeIdentifier": "pass.example.rewards",
    "serialNumber": "0000123", "teamIdentifier": "EXAMPLE123",
    "backgroundColor": "rgb(10, 20, 30)", "foregroundColor": "rgb(255,255,255)",
    "expirationDate": "2030-01-02T03:04:05+02:00",
    style: [
      "primaryFields": [
        ["key": "issuer-specific-42", "label": "Account type", "value": "Special member"]
      ],
      "backFields": [["key": "terms", "label": "Terms", "value": "Keep this card"]],
    ],
    "barcodes": [barcode(format: format)],
    "locations": [["latitude": 55.0, "longitude": 12.0, "relevantText": "Example store"] as JSON],
  ]
}

private func barcode(
  format: String = "PKBarcodeFormatQR", message: any Sendable = "000123456789",
  encoding: String = "utf-8"
) -> JSON {
  [
    "format": format, "message": message, "altText": "000 123 456 789",
    "messageEncoding": encoding,
  ]
}

private func with(_ changes: JSON) -> JSON { pass().merging(changes) { $1 } }

private func without(_ key: String) -> JSON { pass().filter { $0.key != key } }

private func encoded(_ json: JSON) throws -> Data {
  try JSONSerialization.data(withJSONObject: json)
}

private func card(_ json: JSON) throws -> Card {
  try PassImport.card(from: archive([File("pass.json", encoded(json))]), languages: [])
}

private func card(_ files: [File], languages: [String] = []) throws -> Card {
  try PassImport.card(
    from: archive([File("pass.json", encoded(pass()))] + files), languages: languages)
}

private func error(_ json: JSON) -> PassImportError? {
  #expect(throws: PassImportError.self) { try card(json) }
}

private func error(_ files: [File], languages: [String] = []) -> PassImportError? {
  #expect(throws: PassImportError.self) { try card(files, languages: languages) }
}

private func error(_ data: Data) -> PassImportError? {
  #expect(throws: PassImportError.self) { try PassImport.card(from: data, languages: []) }
}

private struct File {
  let name: [UInt8]
  let localName: [UInt8]
  let content: Data
  let compressed: Data
  let method: Int
  let flags: Int
  let size: Int

  init(
    _ name: String, _ content: Data = Data(), localName: String? = nil, method: Int = 0,
    compressed: Data? = nil, flags: Int = 0, size: Int? = nil
  ) {
    self.name = Array(name.utf8)
    self.localName = Array((localName ?? name).utf8)
    self.content = content
    self.compressed = compressed ?? content
    self.method = method
    self.flags = flags
    self.size = size ?? content.count
  }

  static func deflated(
    _ name: String, zeroes count: Int, claiming size: Int? = nil
  ) -> Self {
    Self(
      name, Data(count: count), method: 8, compressed: deflatedZeroes(count), size: size)
  }
}

private func little(_ value: Int, _ count: Int) -> [UInt8] {
  (0..<count).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }
}

private func checksum(_ data: Data) -> Int {
  var value = UInt32.max
  for byte in data {
    value ^= UInt32(byte)
    for _ in 0..<8 { value = value & 1 == 1 ? value >> 1 ^ 0xEDB8_8320 : value >> 1 }
  }
  return Int(~value)
}

private func archive(_ files: [File]) -> Data {
  var output = Data()
  var directory = Data()
  for file in files {
    let crc = little(file.size > 1 << 20 ? 0 : checksum(file.content), 4)
    let sizes = little(file.compressed.count, 4) + little(file.size, 4)
    let common = little(20, 2) + little(file.flags, 2) + little(file.method, 2) + little(0, 4)
    directory += little(0x0201_4B50, 4) + little(20, 2) + common + crc + sizes
    directory += little(file.name.count, 2) + little(0, 12) + little(output.count, 4)
    directory += file.name
    output += little(0x0403_4B50, 4) + common + crc + sizes
    output += little(file.localName.count, 2) + little(0, 2) + file.localName
    output += file.compressed
  }
  let end =
    little(0x0605_4B50, 4) + little(0, 4) + little(files.count, 2) + little(files.count, 2)
    + little(directory.count, 4) + little(output.count, 4) + little(0, 2)
  return output + directory + end
}

/// One fixed Huffman block: a zero literal, runs of 258 at distance 1, then literals.
private func deflatedZeroes(_ count: Int) -> Data {
  var bits: [UInt8] = [1, 1, 0]
  func code(_ value: Int, _ length: Int) {
    bits += (0..<length).reversed().map { UInt8(value >> $0 & 1) }
  }
  func literal() { code(0x30, 8) }
  if count > 0 {
    literal()
    for _ in 0..<(count - 1) / 258 {
      code(0b1100_0101, 8)
      code(0, 5)
    }
    for _ in 0..<(count - 1) % 258 { literal() }
  }
  code(0, 7)
  return Data(
    stride(from: 0, to: bits.count, by: 8).map { start in
      bits[start..<min(start + 8, bits.count)].reversed().reduce(0) { $0 << 1 | $1 }
    })
}

private func png(width: Int = 2, height: Int = 2, marker: UInt8 = 0) -> Data {
  Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 13])
    + Data("IHDR".utf8) + Data(little(width, 4).reversed() + little(height, 4).reversed())
    + Data([marker])
}

// Archives written by Python's zipfile: dynamic deflate, stored, and streamed with descriptors.
private let zipfileDeflated = """
  UEsDBBQAAAAAAAAAIQAAAAAAAAAAAAAAAAAJAAAAZGEubHByb2ovUEsDBBQAAAAIAEGvd10mvvDVNgAAAD4AAAAVAAAA
  ZGEubHByb2ovcGFzcy5zdHJpbmdzHcrBCYAwEACwjFJuDXEJnaDgKUJBqA83dgwVzDvvEybpUnWLUyhGRZjduma3ScXq
  +E9qUhh8UEsDBBQAAAAIAEGvd12ODN7oFwIAABsJAAAJAAAAcGFzcy5qc29uhZZbi9swEEb/itBzuljKzclbW7JQdhu2
  21IKpQ9KPElEfENSut2G/PeiTGDRMFbf4m80xyP7xPZZ7jrXmPAdnLddK5dCjYTs3N609q8JtmvXpgG5FHL1xzR9DXIk
  ZAV+62wfq7HyDC/GVT5WeuP9t9cePlXQBruz4OKCmN4B9t+5t9UenDX1+tRscF1RFIXS41gKYJoUsvrx/vPT4+pW96Fz
  8NG4Si7FWW7M9nhvoa68XIqfZ3mE19hyLOLS2mygjoeP8Ye4Zr9Nfbru6gGgF+FgvdgaV4lCXkbirV8x/SrpX3dBBGda
  vwNnNjUIlRI0Q9C5CXTaP2b6x0n/10P3IkwQ4QAi2DqWE8KEIUxyE0zS/inTP81PME0JM4YwyxNmKWHOEOZ5wjwllAyh
  zN/JMiUsGMIiP8OC2MTpiOHQvVBUSNZIlUUQIxWnJIbDO1FES8V5ieHgHMRLxYmJYWYOIqfi7MQwAyF+Kk5QDDP/c6Ko
  4hzFcPCKEEcVJymGmTmIporzFMPMFSGmas5UDIchmriqOVcxHN6Ops9P9gGaf4ISV/GFQRHj/8xBbNWcrRgOzkFc1Zyr
  GGYuKnFVc65iODgHMVVzpmI4iJgTBGcqhoMI4qnmPMUwc1cW8vLrMhJyY9y2q+D2usdPmNjx9PABK/fX6Mtz5DXgvdlf
  ifiBMZnO5uX1VLfSqt12lW33cckp7N6V8TT/AFBLAQIUAxQAAAAAAAAAIQAAAAAAAAAAAAAAAAAJAAAAAAAAAAAAEAD/
  QQAAAABkYS5scHJvai9QSwECFAMUAAAACABBr3ddJr7w1TYAAAA+AAAAFQAAAAAAAAAAAAAAgAEnAAAAZGEubHByb2ov
  cGFzcy5zdHJpbmdzUEsBAhQDFAAAAAgAQa93XY4M3ugXAgAAGwkAAAkAAAAAAAAAAAAAAIABkAAAAHBhc3MuanNvblBL
  BQYAAAAAAwADALEAAADOAgAADwBtYWRlIGJ5IHppcGZpbGU=
  """
private let zipfileStored = """
  UEsDBBQAAAAAAAAAIQAAAAAAAAAAAAAAAAAJAAAAZGEubHByb2ovUEsDBBQAAAAAAEGvd10mvvDVPgAAAD4AAAAVAAAA
  ZGEubHByb2ovcGFzcy5zdHJpbmdz//4iAFIAZQB3AGEAcgBkAHMAIgAgAD0AIAAiAFMA5gByAGwAaQBnAGUAIABmAG8A
  cgBkAGUAbABlACIAOwBQSwMEFAAAAAAAQa93XSXyD6QtAQAALQEAAAkAAABwYXNzLmpzb257ImZvcm1hdFZlcnNpb24i
  OiAxLCAib3JnYW5pemF0aW9uTmFtZSI6ICJFeGFtcGxlIiwgImRlc2NyaXB0aW9uIjogIlJld2FyZHMiLCAicGFzc1R5
  cGVJZGVudGlmaWVyIjogInBhc3MuZXhhbXBsZS5yZXdhcmRzIiwgInNlcmlhbE51bWJlciI6ICIwMDAwMTIzIiwgInRl
  YW1JZGVudGlmaWVyIjogIkVYQU1QTEUxMjMiLCAic3RvcmVDYXJkIjoge30sICJiYXJjb2RlcyI6IFt7ImZvcm1hdCI6
  ICJQS0JhcmNvZGVGb3JtYXRRUiIsICJtZXNzYWdlIjogIjAwMDEyMzQ1Njc4OSIsICJtZXNzYWdlRW5jb2RpbmciOiAi
  dXRmLTgifV19UEsBAhQDFAAAAAAAAAAhAAAAAAAAAAAAAAAAAAkAAAAAAAAAAAAQAP9BAAAAAGRhLmxwcm9qL1BLAQIU
  AxQAAAAAAEGvd10mvvDVPgAAAD4AAAAVAAAAAAAAAAAAAACAAScAAABkYS5scHJvai9wYXNzLnN0cmluZ3NQSwECFAMU
  AAAAAABBr3ddJfIPpC0BAAAtAQAACQAAAAAAAAAAAAAAgAGYAAAAcGFzcy5qc29uUEsFBgAAAAADAAMAsQAAAOwBAAAP
  AG1hZGUgYnkgemlwZmlsZQ==
  """
private let zipfileStreamed = """
  UEsDBBQACAAIAEGvd10AAAAAAAAAAAAAAAAVAAAAZGEubHByb2ovcGFzcy5zdHJpbmdzHcrBCYAwEACwjFJuDXEJnaDg
  KUJBqA83dgwVzDvvEybpUnWLUyhGRZjduma3ScXq+E9qUhh8UEsHCCa+8NU2AAAAPgAAAFBLAwQUAAgACABBr3ddAAAA
  AAAAAAAAAAAACQAAAHBhc3MuanNvblWPW2vCQBCF/8oyz6lE7cXmrUoKpa1YESmUPozZSVhwd8PMSi8h/72MEbSv5/vO
  DKeDOrLHtCUWFwMUZpwZiNxgcL+YXAxL9ASFgfIbfbsnyAxYkopdq1TJmr6QrShpUWTz09KTpZBc7YhV0HREQ3/EZ1uI
  He6XB78bvDzP8/FkqigR+v9HyveH19VLeeKSItMC2UJhuj4zsEOuoiWBwnx0p1FaWz3PB/J4jN7W2vYkgs1x1vDy+ub2
  bnZ/gcpQRetCo8oh1Vcz6D/7P1BLBwgl8g+kzAAAAC0BAABQSwECFAMUAAgACABBr3ddJr7w1TYAAAA+AAAAFQAAAAAA
  AAAAAAAAgAEAAAAAZGEubHByb2ovcGFzcy5zdHJpbmdzUEsBAhQDFAAIAAgAQa93XSXyD6TMAAAALQEAAAkAAAAAAAAA
  AAAAAIABeQAAAHBhc3MuanNvblBLBQYAAAAAAgACAHoAAAB8AQAAAAA=
  """

private func fixture(_ text: String) throws -> Data {
  try #require(Data(base64Encoded: text, options: .ignoreUnknownCharacters))
}

@Test(arguments: [zipfileDeflated, zipfileStored, zipfileStreamed])
func `zipfile archives are read with their localization`(text: String) throws {
  let card = try PassImport.card(from: fixture(text), languages: ["da-DK"])
  #expect(card.brand == "Example")
  #expect(card.details == "S\u{E6}rlige fordele")
  #expect(card.value == "000123456789")
  #expect(card.fields.count == (text == zipfileDeflated ? 30 : 0))
  #expect(card.fields.last?.label == (text == zipfileDeflated ? "Label 29" : nil))
}

@Test(arguments: [zipfileDeflated, zipfileStored, zipfileStreamed])
func `no changed byte alters the card`(text: String) throws {
  let data = try fixture(text)
  let original = try PassImport.card(from: data, languages: ["da"])
  for index in data.indices {
    for mask: UInt8 in [0x01, 0xFF] {
      var changed = data
      changed[index] ^= mask
      if let card = try? PassImport.card(from: changed, languages: ["da"]) {
        #expect(card == original, "byte \(index)")
      }
    }
  }
}

@Test(arguments: [zipfileDeflated, zipfileStored, zipfileStreamed])
func `every truncation is rejected`(text: String) throws {
  let data = try fixture(text)
  for count in data.indices {
    #expect(throws: PassImportError.damagedArchive) {
      try PassImport.card(from: data.prefix(count), languages: [])
    }
  }
}

@Test func `data slices are read`() throws {
  let data = try Data([0, 0, 0]) + fixture(zipfileStored)
  #expect(try PassImport.card(from: data.dropFirst(3), languages: []).brand == "Example")
}

@Test func `tampered content is damaged`() throws {
  var data = try archive([File("pass.json", encoded(pass()))])
  let range = try #require(data.range(of: Data("000123456789".utf8)))
  data[range.lowerBound] = UInt8(ascii: "9")
  #expect(error(data) == .damagedArchive)
}

@Test func `local and directory headers must agree`() {
  #expect(error([File("logo.png", localName: "icon.png")]) == .damagedArchive)
}

@Test func `encrypted and unknown compression are unsupported`() {
  #expect(error([File("a", flags: 1)]) == .unsupportedArchive)
  #expect(error([File("a", method: 12)]) == .unsupportedArchive)
}

@Test(arguments: [
  "/a", "../pass.json", "a/../b", "a/..", "./a", "a/./b", "a\\b", "a\\\u{301}b", "",
])
func `unsafe paths are rejected`(path: String) {
  #expect(error([File(path)]) == .invalidPath)
}

@Test func `duplicate files are rejected`() {
  #expect(error([File("pass.json")]) == .duplicateFile)
  #expect(error([File("a"), File("a")]) == .duplicateFile)
}

@Test func `directories must be empty`() throws {
  #expect(try card([File("assets/"), .deflated("more/", zeroes: 0)]).brand == "Example")
  #expect(error([File("assets/", Data([1]))]) == .directoryNotEmpty)
  #expect(error([.deflated("assets/", zeroes: 20 << 20)]) == .directoryNotEmpty)
  #expect(error([.deflated("assets/", zeroes: 1000, claiming: 0)]) == .damagedArchive)
}

@Test func `expansion is bounded`() throws {
  #expect(error([.deflated("a.bin", zeroes: 3 << 20)]) == .expandsTooLarge)
  #expect(error([.deflated("a.json", zeroes: 256 << 10 + 1)]) == .expandsTooLarge)
  #expect(error([.deflated("a.strings", zeroes: 256 << 10 + 1)]) == .expandsTooLarge)
  #expect(error([.deflated("a.bin", zeroes: 3 << 20, claiming: 10)]) == .damagedArchive)
  #expect(try card([.deflated("a.json", zeroes: 256 << 10)]).brand == "Example")
}

@Test func `total expansion is bounded`() {
  let files = (0..<17).map { File.deflated("\($0)", zeroes: 1 << 20) }
  #expect(error(files) == .expandsTooLarge)
}

@Test func `package size and entry count are bounded`() throws {
  #expect(error(Data(count: 8 << 20 + 1)) == .packageTooLarge)
  #expect(try card((0..<127).map { File("\($0)") }).brand == "Example")
  #expect(error((0..<128).map { File("\($0)") }) == .tooManyFiles)
}

@Test func `pass JSON must be present and well formed`() {
  func error(_ text: some Sequence<UInt8>) -> PassImportError? {
    CardsTests.error(archive([File("pass.json", Data(text))]))
  }
  #expect(CardsTests.error(archive([])) == .missingPass)
  #expect(CardsTests.error(archive([File("a")])) == .missingPass)
  #expect(error([0x7B, 0xFF, 0x7D]) == .invalidPassText)
  for text in ["", "{", "[]", "1", "{\"a\":}", "{} {}"] {
    #expect(error(text.utf8) == .malformedPass, "\(text)")
  }
  let deep = String(repeating: "[", count: 400) + String(repeating: "]", count: 400)
  #expect(error("{\"a\":\(deep)}".utf8) == .malformedPass)
}

@Test(
  arguments: ["storeCard", "generic", "coupon", "eventTicket", "boardingPass"],
  [
    "PKBarcodeFormatQR": ("QR_CODE", "000123456789"),
    "PKBarcodeFormatCode128": ("CODE_128", "000123456789"),
    "PKBarcodeFormatPDF417": ("PDF_417", "000123456789"),
    "PKBarcodeFormatAztec": ("AZTEC", "000123456789"),
    "PKBarcodeFormatEAN13": ("EAN_13", "0012345678905"),
    "PKBarcodeFormatCode39": ("CODE_39", "0012AB"),
    "PKBarcodeFormatCodabar": ("CODABAR", "A0012B"),
    "PKBarcodeFormatI2of5": ("ITF", "00123456"),
  ])
func `styles and formats keep strings and fields`(
  style: String, format: (key: String, value: (String, String))
) throws {
  var json = pass(style: style)
  json["barcodes"] = [barcode(format: format.key, message: format.value.1)]
  let card = try card(json)
  #expect(card.format == BarcodeFormat(rawValue: format.value.0))
  #expect(card.value == format.value.1)
  #expect(card.brand == "Example")
  #expect(card.label == "My membership")
  #expect(card.details == "Rewards\n\n000 123 456 789")
  #expect(card.source == CardSource(issuer: "pass.example.rewards", serialNumber: "0000123"))
  #expect(card.expiresAt == Date(timeIntervalSince1970: 1_893_546_245))
  #expect(
    card.fields == [
      CardField(
        key: "issuer-specific-42", label: "Account type", value: "Special member",
        section: .primary),
      CardField(key: "terms", label: "Terms", value: "Keep this card", section: .back),
    ])
  #expect(card.background == RGBColor(red: 10, green: 20, blue: 30))
  #expect(card.foreground == .white)
  #expect(card.stores.map(\.name) == ["Example store"])
  #expect(card.stores.first?.coordinate == Coordinate(latitude: 55, longitude: 12))
}

@Test func `reimport keeps identities that depend on type and serial`() throws {
  let first = try card(pass())
  let second = try card(with(["description": "Changed"]))
  #expect(first.id == second.id)
  #expect(first.stores.map(\.id) == second.stores.map(\.id))
  #expect(try card(with(["serialNumber": "123"])).id != first.id)
  let split = try ["a:b", "a"].map { type in
    try card(with(["passTypeIdentifier": type, "serialNumber": type == "a" ? "b:c" : "c"])).id
  }
  #expect(split[0] != split[1])
}

@Test(arguments: [
  "teamIdentifier", "passTypeIdentifier", "serialNumber", "organizationName", "description",
])
func `required fields must be nonblank strings`(key: String) {
  #expect(error(without(key)) == .missingField(key))
  #expect(error(with([key: " "])) == .missingField(key))
  #expect(error(with([key: 5])) == .missingField(key))
}

@Test func `version and style are required`() {
  #expect(error(without("formatVersion")) == .unsupportedVersion)
  #expect(error(with(["formatVersion": 2])) == .unsupportedVersion)
  #expect(error(with(["formatVersion": "1"])) == .unsupportedVersion)
  #expect(error(with(["formatVersion": true])) == .unsupportedVersion)
  #expect(error(without("storeCard")) == .unsupportedStyle)
  #expect(error(with(["coupon": JSON()])) == .unsupportedStyle)
}

@Test func `first supported barcode is used`() throws {
  let unknown = barcode(format: "PKBarcodeFormatNew", message: 1)
  let aztec = barcode(format: "PKBarcodeFormatAztec")
  let card = try card(with(["barcodes": [unknown, aztec, barcode()]]))
  #expect(card.format == BarcodeFormat(rawValue: "AZTEC"))
  #expect(error(with(["barcodes": [unknown]])) == .unsupportedBarcodeFormat)
}

@Test func `legacy barcode is used without barcodes`() throws {
  var json = without("barcodes")
  json["barcode"] = barcode(message: "0042")
  #expect(try card(json).value == "0042")
  json["barcodes"] = [JSON]()
  #expect(try card(json).format == .none)
}

@Test func `barcode message must be a nonempty string`() {
  for message: any Sendable in [123, "", true] {
    #expect(error(with(["barcodes": [barcode(message: message)]])) == .invalidBarcodeMessage)
  }
  #expect(
    error(with(["barcodes": [["format": "PKBarcodeFormatQR"]]])) == .invalidBarcodeMessage)
}

@Test func `barcode encoding must preserve the value`() throws {
  func json(_ message: String, _ encoding: String) -> JSON {
    with(["barcodes": [barcode(message: message, encoding: encoding)]])
  }
  #expect(try card(json("0\u{E9}", "ISO-8859-1")).value == "0\u{E9}")
  #expect(try card(json("0\u{20AC}", "UTF-8")).value == "0\u{20AC}")
  #expect(error(json("0\u{20AC}", "iso-8859-1")) == .invalidBarcodeMessage)
  for encoding in ["shift_jis", "utf-16", "windows-1252", ""] {
    #expect(error(json("0", encoding)) == .unsupportedBarcodeEncoding)
  }
}

@Test func `invalid codes report the card error`() {
  let json = with(["barcodes": [barcode(format: "PKBarcodeFormatEAN13", message: "12")]])
  #expect(error(json) == .invalidCard(.invalidCode))
}

@Test func `pass without barcode keeps fields and validity`() throws {
  var json = without("barcodes")
  json["voided"] = true
  let card = try card(json)
  #expect(card.format == .none)
  #expect(card.value.isEmpty)
  #expect(card.fields.count == 2)
  #expect(card.details == "Rewards")
  #expect(!card.isUsable(at: Date(timeIntervalSince1970: 0)))
}

@Test(arguments: [
  ("2030-01-02T03:04:05+02:00", 1_893_546_245.0), ("2030-01-02T01:04Z", 1_893_546_240),
  ("2030-01-01T20:04:05.500-05:00", 1_893_546_245.5),
])
func `expiration dates are read`(text: String, expected: Double) throws {
  #expect(
    try card(with(["expirationDate": text])).expiresAt == Date(timeIntervalSince1970: expected))
}

@Test(arguments: ["", "soon", "2030-01-02", "2030-02-30T00:00:00Z", "2030-01-02T25:00:00Z"])
func `invalid expiration dates are rejected`(text: String) {
  #expect(error(with(["expirationDate": text])) == .invalidExpirationDate)
}

@Test(arguments: ["rgb(256,0,0)", "rgb(1,2)", "#FFFFFF", "rgb(-1,0,0)"])
func `invalid colors are rejected`(text: String) {
  #expect(error(with(["backgroundColor": text])) == .invalidColor)
  #expect(error(with(["foregroundColor": text])) == .invalidColor)
}

@Test func `missing colors fall back`() throws {
  let card = try card(without("backgroundColor").filter { $0.key != "foregroundColor" })
  #expect(card.background == .teal)
  #expect(card.foreground == .white)
}

@Test(arguments: [(10, 50.0), (50, 50), (150, 150), (1000, 1000), (5000, 1000)])
func `store radius uses supported limits`(requested: Int, expected: Double) throws {
  #expect(try card(with(["maxDistance": requested])).stores.map(\.radius) == [expected])
}

@Test func `invalid locations are rejected`() throws {
  func json(_ latitude: any Sendable, count: Int = 1) -> JSON {
    with([
      "locations": Array(repeating: ["latitude": latitude, "longitude": 12] as JSON, count: count)
    ])
  }
  let stores = try card(json(55, count: 10)).stores
  #expect(stores.map(\.name) == Array(repeating: "Example", count: 10))
  #expect(Set(stores.map(\.id)).count == 10)
  #expect(error(json(55, count: 11)) == .tooManyLocations)
  #expect(error(json(91)) == .invalidLocation)
  #expect(error(json("north")) == .invalidLocation)
  #expect(error(with(["locations": [JSON()]])) == .invalidLocation)
  #expect(error(with(["maxDistance": 0])) == .invalidRadius)
  #expect(error(with(["maxDistance": "far"])) == .invalidRadius)
}

@Test func `field values keep their text`() throws {
  func fields(_ values: [any Sendable]) -> JSON {
    with(["storeCard": ["headerFields": values.map { ["key": "k", "value": $0] as JSON }]])
  }
  let card = try card(fields(["007", 12, 19.5, true, 12_345_678_901_234]))
  #expect(card.fields.map(\.value) == ["007", "12", "19.5", "true", "12345678901234"])
  #expect(error(fields([[1]])) == .invalidField)
  #expect(error(fields([NSNull()])) == .invalidField)
  #expect(error(fields(Array(repeating: "x", count: 101))) == .tooManyFields)
}

private func strings(_ language: String, _ text: String) -> File {
  File("\(language).lproj/pass.strings", Data(text.utf8))
}

@Test func `localization translates text but not the code`() throws {
  let file = strings(
    "da",
    """
    /* "Special member" = "Comment"; */
    "Special member" = "S\\U00e6rligt \\"medlem\\" // \\uD83D\\uDE00";
    // "Example" = "Comment";
    "000123456789" = "Wrong code"; "0000123" = "Wrong serial";
    "Example store" = "Butik";
    """)
  let card = try card([file], languages: ["da-DK"])
  #expect(card.fields.first?.value == "S\u{E6}rligt \"medlem\" // \u{1F600}")
  #expect(card.brand == "Example")
  #expect(card.value == "000123456789")
  #expect(card.source?.serialNumber == "0000123")
  #expect(card.stores.map(\.name) == ["Butik"])
}

@Test(arguments: [
  (["pt-BR"], "pt-BR"), (["pt-PT"], "pt"), (["sv", "pt-PT"], "pt"), (["en-GB"], "en_GB"),
  (["zh-Hans-CN"], "zh-Hans"), (["sv"], "Example"), ([], "Example"),
])
func `most preferred localization is used`(languages: [String], brand: String) throws {
  let files = ["en_GB", "pt", "pt-BR", "zh-Hans"].map { strings($0, "\"Example\" = \"\($0)\";") }
  #expect(try card(files, languages: languages).brand == brand)
}

@Test func `invalid localization is rejected only when used`() throws {
  for file in [
    strings("da", #""Example" = "\U12";"#), strings("da", "\"Example"),
    File("da.lproj/pass.strings", Data([0x22, 0xFF, 0x22])),
  ] {
    #expect(error([file], languages: ["da"]) == .invalidLocalization)
    #expect(try card([file], languages: ["en"]).brand == "Example")
  }
}

@Test func `logo prefers localization then scale then icon`() throws {
  let icon = File("icon.png", png(marker: 1))
  let small = File("logo.png", png(marker: 2))
  let large = File("logo@2x.png", png(marker: 3))
  let danish = File("da.lproj/logo.png", png(marker: 4))
  #expect(try card([]).logo == nil)
  #expect(try card([icon]).logo == icon.content)
  #expect(try card([icon, small, large]).logo == large.content)
  #expect(try card([icon, small, large, danish], languages: ["da-DK"]).logo == danish.content)
  #expect(try card([icon, small, large, danish], languages: ["en"]).logo == large.content)
}

@Test func `unreadable or huge logos are rejected`() {
  #expect(error([File("logo.png", Data("GIF89a".utf8))]) == .invalidImage)
  #expect(error([File("logo.png", png(width: 0))]) == .invalidImage)
  #expect(error([File("logo.png", png(width: 2001, height: 2000))]) == .invalidImage)
  let largest = png(width: 0xFFFF_FFFF, height: 0xFFFF_FFFF)
  #expect(error([File("logo.png", largest)]) == .invalidImage)
  #expect(error([File("logo.png", png() + Data(count: 2 << 20))]) == .expandsTooLarge)
}
