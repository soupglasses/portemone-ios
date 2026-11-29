// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes
import Cards
import Foundation
import Geofencing
import Testing

private let now = Date(timeIntervalSince1970: 1_000_000)
private let metersPerDegree = Double.pi * 6_371_000 / 180

private func store(_ id: String, meters: Double = 0, radius: Double = 150) -> Store {
  Store(
    id: id, name: id, coordinate: Coordinate(latitude: 0, longitude: meters / metersPerDegree),
    radius: radius)
}

private func card(_ id: String, stores: [Store] = [], expiresAt: Date? = nil) -> Card {
  Card(
    id: id, brand: "Brutto", label: "Minus", format: .qrCode, value: "0012", stores: stores,
    expiresAt: expiresAt)
}

private func fix(meters: Double, accuracy: Double = 10, age: TimeInterval = 0) -> LocationFix {
  LocationFix(
    coordinate: Coordinate(latitude: 0, longitude: meters / metersPerDegree),
    accuracy: accuracy, date: now - age)
}

private func temporaryFile() -> URL {
  FileManager.default.temporaryDirectory
    .appending(path: UUID().uuidString).appending(path: "wallet.json")
}

/// The fixture is a wallet as people have it on their phones, so it only ever gains cards.
@Test func `a wallet saved earlier still opens`() async throws {
  let cards = try await CardStore(
    file: URL(filePath: #filePath).deletingLastPathComponent()
      .appending(path: "../Fixtures/wallet.json")
  ).cards()
  #expect(
    cards.first
      == Card(
        id: "full", brand: "Brutto", label: "Minus", background: RGBColor(hex: 0x652A7C),
        format: .ean13, value: "5901234123457",
        stores: [
          Store(
            id: "s", name: "Centrum", address: "Main Street 1",
            coordinate: Coordinate(latitude: 55.5, longitude: 12.5), radius: 200)
        ],
        expiresAt: Date(timeIntervalSinceReferenceDate: 900_000_000), isVoided: true,
        details: "Rewards", logo: Data([1, 2]), drawnLogo: Data([3]),
        fields: [CardField(key: "k", label: "Level", value: "Gold", section: .back)],
        source: CardSource(issuer: "pass.example", serialNumber: "12/34")))
  let formats: [Card.ID: BarcodeFormat] = [
    "NONE": .none, "CODE_128": .code128, "QR_CODE": .qrCode, "PDF_417": .pdf417, "AZTEC": .aztec,
    "CODE_39": .code39, "CODE_93": .code93, "EAN_8": .ean8, "UPC_A": .upcA, "UPC_E": .upcE,
    "ITF": .itf, "ITF_14": .itf14, "CODABAR": .codabar, "DATA_MATRIX": .dataMatrix,
  ]
  #expect(
    Dictionary(uniqueKeysWithValues: cards.dropFirst().map { ($0.id, $0.format) }) == formats)
}

@Test func `saved cards survive reopening with leading zeroes`() async throws {
  let file = temporaryFile()
  defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
  let saved = card("a", stores: [store("s")], expiresAt: now)
  try await CardStore(file: file).save(saved)
  let reopened = try await CardStore(file: file).cards()
  #expect(reopened == [saved])
  #expect(reopened.first?.value == "0012")
}

@Test func `saving again edits in place and deleting removes`() async throws {
  let file = temporaryFile()
  defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
  let wallet = CardStore(file: file)
  try await wallet.save(card("a"))
  try await wallet.save(card("b"))
  var edited = card("a")
  edited.label = "Plus"
  #expect(try await wallet.save(edited).map(\.label) == ["Plus", "Minus"])
  #expect(try await wallet.delete(id: "a").map(\.id) == ["b"])
}

@Test func `an unreadable wallet is reported and kept`() async throws {
  let file = temporaryFile()
  let folder = file.deletingLastPathComponent()
  defer { try? FileManager.default.removeItem(at: folder) }
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  try Data("broken".utf8).write(to: file)
  let wallet = CardStore(file: file)
  await #expect(throws: (any Error).self) { try await wallet.cards() }
  await #expect(throws: (any Error).self) { try await wallet.save(card("a")) }
  #expect(try Data(contentsOf: file) == Data("broken".utf8))
}

@Test func `incomplete cards are refused`() {
  #expect(throws: CardError.missingBrand) {
    try Card(brand: " ", label: "x", value: "1").validate()
  }
  #expect(throws: CardError.missingLabel) { try Card(brand: "x", value: "1").validate() }
  #expect(throws: CardError.self) {
    try Card(brand: "x", label: "y", format: .ean13, value: "5901234123458").validate()
  }
  #expect(throws: Never.self) { try Card(brand: "x", label: "y", format: .none).validate() }
}

@Test func `nearby cards are ranked by distance and split from the rest`() {
  let cards = [
    card("far", stores: [store("f", meters: 400)]), card("home"),
    card("near", stores: [store("n", meters: 50)]),
    card("expired", stores: [store("e")], expiresAt: now),
  ]
  let sections = WalletSections(
    cards: cards, inside: ["f", "n", "e"], position: Coordinate(latitude: 0, longitude: 0), at: now)
  #expect(sections.nearby.map(\.id) == ["near", "far"])
  #expect(sections.other.map(\.id) == ["home"])
  #expect(sections.inactive.map(\.id) == ["expired"])
}

@Test func `without a position nearby cards keep their saved order`() {
  let cards = [card("one", stores: [store("a", meters: 500)]), card("two", stores: [store("b")])]
  let sections = WalletSections(cards: cards, inside: ["a", "b"], position: nil, at: now)
  #expect(sections.nearby.map(\.id) == ["one", "two"])
}

@Test func `a card is as far as its nearest store, in round steps`() {
  let here = Coordinate(latitude: 0, longitude: 0)
  let distances = [30: 100, 440: 400, 460: 500, 1_240: 1_200, 12_600: 13_000] as [Double: Double]
  for (meters, shown) in distances {
    let card = card("c", stores: [store("far", meters: 900_000), store("near", meters: meters)])
    #expect(card.distance(from: here) == shown)
  }
  #expect(card("none").distance(from: here) == nil)
}

@Test func `presence needs certainty to enter and to leave`() {
  let stores = [store("s", radius: 150)]
  let outside = Set<Store.ID>()
  #expect(outside.updated(with: fix(meters: 100), stores: stores, at: now) == ["s"])
  #expect(outside.updated(with: fix(meters: 145), stores: stores, at: now).isEmpty)
  #expect(Set(["s"]).updated(with: fix(meters: 155), stores: stores, at: now) == ["s"])
  #expect(Set(["s"]).updated(with: fix(meters: 200), stores: stores, at: now).isEmpty)
}

@Test func `unusable fixes keep presence for stores that still exist`() {
  let stores = [store("s")]
  for unusable in [fix(meters: 9_000, age: 31), fix(meters: 9_000, accuracy: -1)] {
    #expect(Set(["s", "deleted"]).updated(with: unusable, stores: stores, at: now) == ["s"])
  }
}

@Test func `a fix from before a store was reached or left does not undo that`() {
  let stores = [store("s")]
  let older = fix(meters: 0, age: 10)
  let newer = fix(meters: 0, age: 1)
  let olderAway = fix(meters: 9_000, age: 10)
  let newerAway = fix(meters: 9_000, age: 1)
  let events = ["s": now - 5]
  let outside = Set<Store.ID>()
  #expect(outside.updated(with: older, stores: stores, events: events, at: now).isEmpty)
  #expect(outside.updated(with: newer, stores: stores, events: events, at: now) == ["s"])
  #expect(Set(["s"]).updated(with: olderAway, stores: stores, events: events, at: now) == ["s"])
  #expect(Set(["s"]).updated(with: newerAway, stores: stores, events: events, at: now).isEmpty)
}

@Test func `a wallet is readable before it is first saved and after`() async throws {
  let file = temporaryFile()
  defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
  let wallet = CardStore(file: file)
  #expect(wallet.isReadable)
  try await wallet.save(card("a"))
  #expect(wallet.isReadable)
}

@Test(.disabled(if: NSUserName() == "root", "root can read every file"))
func `a locked wallet is not readable until it is unlocked`() async throws {
  let file = temporaryFile()
  defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
  let wallet = CardStore(file: file)
  try await wallet.save(card("a"))
  let path = file.path(percentEncoded: false)
  try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: path)
  #expect(!wallet.isReadable)
  try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
  #expect(wallet.isReadable)
}

@Test(arguments: RGBColor.swatches + [.white, .black, RGBColor(hex: 0xE9BB43)])
func `foreground is readable`(on color: RGBColor) {
  #expect(color.contrast(with: color.readableForeground) >= 4.5)
}
