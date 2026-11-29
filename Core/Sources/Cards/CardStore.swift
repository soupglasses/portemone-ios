// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Foundation

/// The wallet as one JSON file, replaced atomically on every change.
public actor CardStore {
  private struct Wallet: Codable {
    var version = 1
    var cards: [Card]
  }

  private let file: URL
  private var loaded: [Card]?

  public init(file: URL) { self.file = file }

  /// False for a file that exists but is locked, as before the first unlock after a restart.
  public nonisolated var isReadable: Bool {
    do {
      try FileHandle(forReadingFrom: file).close()
      return true
    } catch {
      return !FileManager.default.fileExists(atPath: file.path(percentEncoded: false))
    }
  }

  public func cards() throws -> [Card] {
    if let loaded { return loaded }
    let cards: [Card]
    do {
      cards = try JSONDecoder().decode(Wallet.self, from: Data(contentsOf: file)).cards
    } catch CocoaError.fileReadNoSuchFile {
      cards = []
    }
    loaded = cards
    return cards
  }

  @discardableResult
  public func save(_ card: Card) throws -> [Card] {
    try card.validate()
    var cards = try cards()
    if let index = cards.firstIndex(where: { $0.id == card.id }) {
      cards[index] = card
    } else {
      cards.append(card)
    }
    return try write(cards)
  }

  public func delete(id: Card.ID) throws -> [Card] {
    try write(cards().filter { $0.id != id })
  }

  private func write(_ cards: [Card]) throws -> [Card] {
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    #if os(iOS)
      // Arrivals are handled while the phone is locked.
      let options: Data.WritingOptions = [
        .atomic, .completeFileProtectionUntilFirstUserAuthentication,
      ]
    #else
      let options: Data.WritingOptions = .atomic
    #endif
    try JSONEncoder().encode(Wallet(cards: cards)).write(to: file, options: options)
    loaded = cards
    return cards
  }
}
