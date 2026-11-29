// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import ActivityKit
import CardKit
import Cards
import Foundation

/// Has Apple start a Live Activity, which an app in the background may not do itself. The request
/// goes through a relay that signs it for Apple, and says neither which card nor which store.
struct CardPush {
  private static let tokenKey = "pushToStartToken"
  private nonisolated static let cardsKey = "pushedCards"
  /// A build without a relay only shows the notification.
  private static let relay = (Bundle.main.object(forInfoDictionaryKey: "RelayURL") as? String)
    .flatMap(URL.init(string:))

  private struct Request: Encodable {
    let token: String
    let topic: String
    let payload: Payload
  }

  private struct Payload: Encodable {
    struct APS: Encodable {
      enum CodingKeys: String, CodingKey {
        case timestamp, event, attributes, alert
        case state = "content-state"
        case attributesType = "attributes-type"
      }

      /// The iPhone translates the text, so the push does not say which language it reads.
      struct Alert: Encodable {
        struct Text: Encodable {
          enum CodingKeys: String, CodingKey {
            case key = "loc-key"
          }

          let key: String
        }

        let title = Text(key: "Your card is ready")
        let body = Text(key: "Tap to show it")
      }

      /// Has nothing that could hold a card.
      struct State: Encodable {}

      let timestamp: Int
      let event = "start"
      let state = State()
      let attributesType = String(describing: CardActivity.self)
      let attributes: CardActivity
      let alert = Alert()
    }

    let aps: APS
  }

  static var canStart: Bool {
    relay != nil && UserDefaults.standard.string(forKey: tokenKey) != nil
  }

  /// The card of a Live Activity that a push started, which is named differently every time.
  nonisolated static func card(pushedAs name: String) -> Card.ID? {
    UserDefaults.standard.dictionary(forKey: cardsKey)?[name] as? Card.ID
  }

  /// Call at launch, as iOS hands out the token that a push is addressed to at any time.
  static func readTokens() async {
    // A token from an earlier launch is not always reported again.
    if let token = Activity<CardActivity>.pushToStartToken { save(token) }
    for await token in Activity<CardActivity>.pushToStartTokenUpdates { save(token) }
  }

  private static func save(_ token: Data) {
    UserDefaults.standard.set(token.map { String(format: "%02x", $0) }.joined(), forKey: tokenKey)
  }

  /// The Live Activity starts as an empty card, for the app to fill in. Returns whether Apple took
  /// the push.
  func start(_ card: Card) async -> Bool {
    let defaults = UserDefaults.standard
    guard let relay = Self.relay, let token = defaults.string(forKey: Self.tokenKey),
      let topic = Bundle.main.bundleIdentifier
    else { return false }
    let name = UUID().uuidString
    let shown = Set(Activity<CardActivity>.activities.map(\.attributes.cardID))
    var cards = defaults.dictionary(forKey: Self.cardsKey)?.filter { shown.contains($0.key) } ?? [:]
    cards[name] = card.id
    defaults.set(cards, forKey: Self.cardsKey)
    CardActivity.save(card, logo: card.drawnLogo ?? card.logo, pushedAs: name)
    do {
      let payload = Payload(
        aps: .init(
          timestamp: Int(Date.now.timeIntervalSince1970), attributes: CardActivity(cardID: name)))
      var request = URLRequest(url: relay, timeoutInterval: 10)
      request.httpMethod = "POST"
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      // The defaults name the app's build, the version of iOS and the person's languages.
      request.setValue("Portemone", forHTTPHeaderField: "User-Agent")
      request.setValue("en", forHTTPHeaderField: "Accept-Language")
      request.httpBody = try JSONEncoder().encode(
        Request(token: token, topic: topic, payload: payload))
      let (_, response) = try await URLSession.shared.data(for: request)
      let status = (response as? HTTPURLResponse)?.statusCode ?? 0
      Diagnostics.record("Live Activity push answered \(status)")
      // Apple no longer knows the token, and hands out another one when there is one.
      if status == 410 { defaults.removeObject(forKey: Self.tokenKey) }
      return status == 200
    } catch {
      Diagnostics.record(
        "Live Activity push failed: \((error as NSError).domain) \((error as NSError).code)")
      return false
    }
  }
}
