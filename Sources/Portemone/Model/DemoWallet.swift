// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
#if DEBUG
  import CardKit
  import Cards
  import Foundation
  import Geofencing
  import UserNotifications

  /// Fictional cards in a temporary wallet, for UI tests and screenshots.
  enum DemoWallet {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("--demo") }
    static var isEmptyRequested: Bool { ProcessInfo.processInfo.arguments.contains("--demo-empty") }

    static var isTravelRequested: Bool {
      ProcessInfo.processInfo.arguments.contains("--demo-travel")
    }
    static var isDemo: Bool { isRequested || isEmptyRequested || isTravelRequested }

    static func store() -> CardStore {
      let file = URL.temporaryDirectory.appending(path: "demo-wallet.json")
      try? FileManager.default.removeItem(at: file)
      return CardStore(file: file)
    }

    static func defaults() -> UserDefaults {
      let name = "demo"
      UserDefaults.standard.removePersistentDomain(forName: name)
      let defaults = UserDefaults(suiteName: name) ?? .standard
      if isRequested { defaults.set(["brutto", "kiosk"], forKey: ArrivalMonitor.Key.inside) }
      return defaults
    }

    static func fill(_ store: CardStore) async {
      guard isRequested || isTravelRequested else { return }
      if isTravelRequested {
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
      }
      for var card in cards {
        card.drawnLogo = await LogoArtwork.drawing(card.logo, on: card.background)
        _ = try? await store.save(card)
      }
    }

    private static let cards = [
      Card(
        id: "demo-brutto", brand: "Brutto", label: "Minus", background: RGBColor(hex: 0x662C7D),
        format: .qrCode, value: "001234567890",
        stores: [store("brutto", "Brutto, Centrum", 55.6786, 12.5720)],
        logo: logo("brutto-minus")),
      Card(
        id: "demo-kiosk", brand: "Tudsen", label: "Snack Club",
        background: RGBColor(hex: 0x2CC4B4), format: .ean13, value: "5901234123457",
        stores: [store("kiosk", "Tudsen, Havnen", 55.6762, 12.5920)],
        logo: logo("tudsen")),
      Card(
        id: "demo-beauty", brand: "Blankas", label: "Club",
        background: RGBColor(hex: 0xF4B3C6), format: .dataMatrix, value: "BLANK-0000-0011",
        logo: logo("blankas")),
      Card(
        id: "demo-furniture", brand: "Flatpack", label: "Family",
        background: RGBColor(hex: 0xD3122E), format: .code128, value: "FLAT-0000-0042",
        stores: [store("furniture", "Flatpack, Nord", 55.7010, 12.5600)],
        logo: logo("flatpack-family")),
      Card(
        id: "demo-bikes", brand: "Låst Cykler", label: "Medlem",
        background: RGBColor(hex: 0xFFC93C), format: .aztec, value: "LAAST-0000-0024",
        logo: logo("laast-cykler")),
      Card(
        id: "demo-tools", brand: "Gem & Glem", label: "Medlem",
        background: RGBColor(hex: 0xF58A3C), format: .pdf417, value: "GLEM-0000-0007",
        expiresAt: Date(timeIntervalSince1970: 1_700_000_000),
        logo: logo("gem-og-glem")),
    ]

    private static func store(
      _ id: String, _ name: String, _ latitude: Double, _ longitude: Double
    ) -> Store {
      Store(
        id: id, name: name, coordinate: Coordinate(latitude: latitude, longitude: longitude),
        radius: 200)
    }

    private static func logo(_ name: String) -> Data? {
      Bundle.resources.url(forResource: name, withExtension: "png")
        .flatMap { try? Data(contentsOf: $0) }
    }
  }
#endif
