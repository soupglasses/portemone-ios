// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CardKit
import Cards
import Foundation
import Geofencing
import Observation

@Observable
final class WalletModel {
  enum Phase: Equatable {
    case loading
    case ready
    case failed
  }

  private(set) var phase = Phase.loading
  private(set) var cards: [Card] = []
  /// Presence as last shown. Changes wait here while they would move the list under the person's
  /// hand, until the person asks for them.
  private(set) var sections = WalletSections(cards: [], inside: [], position: nil, at: .now)
  private(set) var hasPendingPresence = false
  /// Where the phone was when it was last located, or nil when that failed.
  private(set) var position: Coordinate?
  /// Whether the person has scrolled the list since they opened the app.
  var isListInUse = false
  var path: [Route] = []
  var selectedTab = AppTab.cards
  var sheet: WalletSheet?
  var hasUnsavedEdits = false
  var importError: LocalizedStringResource?

  private var importedCard: Card?
  private var pendingImportError: LocalizedStringResource?
  private var loading: Task<Void, Never>?
  private let store: CardStore
  let arrivals: ArrivalMonitor
  let activities = CardActivities()

  init(store: CardStore, arrivals: ArrivalMonitor) {
    self.store = store
    self.arrivals = arrivals
    arrivals.onChange = { [weak self] in self?.presenceChanged() }
  }

  func load() async {
    let task = Task { await readCards() }
    loading = task
    await task.value
  }

  private func readCards() async {
    do {
      cards = try await store.cards()
      showCurrentPresence()
      phase = .ready
    } catch {
      phase = .failed
      return
    }
    // An arrival is matched against the cards, so they come first.
    await arrivals.update(cards: cards)
    await arrivals.resume()
    await activities.update(cards: cards)
  }

  func retry() async {
    phase = .loading
    await load()
  }

  func save(_ card: Card) async throws {
    var card = card
    card.drawnLogo = await LogoArtwork.drawing(card.logo, on: card.background)
    cards = try await store.save(card)
    await cardsChanged()
  }

  func delete(_ card: Card) async throws {
    cards = try await store.delete(id: card.id)
    path.removeAll { $0 == .card(card.id) }
    await cardsChanged()
  }

  func card(id: Card.ID) -> Card? { cards.first { $0.id == id } }

  /// Call when the app is opened. What changed while it was closed shows at once, and what locating
  /// the phone then finds shows by itself.
  func becameActive() async {
    isListInUse = false
    await loadIfNeeded()
    guard phase == .ready else { return }
    showCurrentPresence()
    await checkPresence()
  }

  /// Locates the phone and looks for changes.
  func checkPresence() async {
    await loadIfNeeded()
    // Without the cards, every store would look left.
    guard phase == .ready else { return }
    await arrivals.resume()
    guard !cards.allSatisfy(\.stores.isEmpty) else { return }
    await arrivals.refresh()
    position = arrivals.position
    presenceChanged()
  }

  /// How far the card's nearest store was when the phone was last located.
  func distance(to card: Card) -> Measurement<UnitLength>? {
    position.flatMap(card.distance(from:)).map { Measurement(value: $0, unit: .meters) }
  }

  func showCurrentPresence() {
    hasPendingPresence = false
    sections = currentSections()
  }

  /// What opens the app can arrive before its cards.
  func loadIfNeeded() async {
    guard phase == .loading else { return }
    if let loading { await loading.value } else { await load() }
  }

  func open(_ url: URL) async {
    if url.isFileURL {
      await importPass(.success(url))
    } else if let id = CardLink.cardID(in: url) {
      await present(CardPush.card(pushedAs: id) ?? id)
    }
  }

  /// Call at launch, as a push wakes the app to fill in the Live Activity that it started.
  func fillPushedActivities() async {
    await activities.pushed { [self] card in
      await loadIfNeeded()
      await activities.update(cards: cards)
      await arrivals.endUnlessNearby(card)
    }
  }

  func present(_ id: Card.ID) async {
    await loadIfNeeded()
    guard card(id: id) != nil else { return }
    selectedTab = .cards
    path = [.card(id)]
    if !hasUnsavedEdits { sheet = nil }
  }

  func importPass(_ file: Result<URL, any Error>) async {
    importError = nil
    do {
      let card = try await PassFile.card(at: file.get())
      await loadIfNeeded()
      if phase == .ready {
        importedCard = card
      } else {
        pendingImportError = "Could not load cards"
      }
    } catch {
      pendingImportError = PassFile.message(for: error)
    }
    selectedTab = .cards
    if sheet == nil {
      showImport()
    } else if !hasUnsavedEdits {
      sheet = nil
    }
  }

  func sheetDismissed() {
    // A sheet that replaced the dismissed one is already up.
    guard sheet == nil else { return }
    hasUnsavedEdits = false
    showImport()
  }

  /// At its store, an opened card also goes to the Lock Screen. Only the foreground may start that.
  func opened(_ card: Card) {
    // Otherwise nothing would notice that the store was left.
    guard arrivals.isWatching, arrivals.canMonitor,
      currentSections().nearby.contains(where: { $0.id == card.id })
    else { return }
    // Best effort: the card is already open.
    Task { try? await activities.show(card) }
  }

  private func showImport() {
    if var card = importedCard {
      importedCard = nil
      let existing = self.card(id: card.id)
      if let existing { card.stores = existing.stores }
      sheet = .editor(card, isNew: existing == nil)
    } else if let error = pendingImportError {
      pendingImportError = nil
      importError = error
    }
  }

  private func cardsChanged() async {
    showCurrentPresence()
    await arrivals.update(cards: cards)
    showCurrentPresence()
    await activities.update(cards: cards)
  }

  private func presenceChanged() {
    guard phase == .ready else { return }
    // Nothing moves under a hand while the list is off screen, or was not touched since opening.
    if !isListInUse || !path.isEmpty || selectedTab != .cards || sheet != nil {
      showCurrentPresence()
    } else {
      hasPendingPresence = currentSections() != sections
    }
  }

  private func currentSections() -> WalletSections {
    WalletSections(
      cards: cards, inside: arrivals.inside, position: arrivals.position, at: .now)
  }
}

enum AppTab {
  case cards
  case map
}

enum WalletSheet: Identifiable {
  case settings
  case editor(Card, isNew: Bool)

  var id: String {
    switch self {
    case .settings: "settings"
    case .editor(let card, _): "editor \(card.id)"
    }
  }
}

enum Route: Hashable {
  case card(Card.ID)
  case inactiveCards
}
