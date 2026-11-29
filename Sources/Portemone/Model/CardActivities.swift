// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import ActivityKit
import CardKit
import Cards

/// The Live Activities that show cards on the Lock Screen.
struct CardActivities {
  static var areAllowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

  static var isShowing: Bool {
    Activity<CardActivity>.activities.contains { $0.activityState == .active }
  }

  /// Only the foreground may start one.
  func show(_ card: Card) async throws {
    let content = try await Self.content(for: card)
    // Nothing waits from here until the others are found, so the last one shown is the only one.
    let exists = Activity<CardActivity>.activities.contains {
      $0.cardID == card.id && $0.activityState == .active
    }
    if !exists {
      do {
        _ = try Activity.request(attributes: CardActivity(cardID: card.id), content: content)
        let logo = content.state.face?.logo.map { "a logo of \($0.count) bytes" } ?? "no logo"
        Diagnostics.record("Live Activity started with \(logo)")
      } catch {
        Diagnostics.record("Live Activity failed: \(error)")
        throw error
      }
    }
    await end { $0 != card.id }
    for activity in Activity<CardActivity>.activities where activity.activityState == .ended {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
    guard exists else { return }
    for activity in Activity<CardActivity>.activities where activity.cardID == card.id {
      await activity.update(content)
    }
  }

  /// The Lock Screen follows edits, and lets go of cards that can no longer be used.
  func update(cards: [Card]) async {
    let usable = cards.filter { $0.isUsable(at: .now) }
    await end { id in !usable.contains { $0.id == id } }
    for activity in Activity<CardActivity>.activities {
      guard let card = usable.first(where: { $0.id == activity.cardID }),
        let content = try? await Self.content(for: card), content.state != activity.content.state
      else { continue }
      await activity.update(content)
    }
  }

  func end(where isOver: (Card.ID) -> Bool) async {
    for activity in Activity<CardActivity>.activities where isOver(activity.cardID) {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }

  /// Reports the card of every Live Activity that a push starts, which is empty until updated.
  func pushed(_ fill: (Card.ID) async -> Void) async {
    for await activity in Activity<CardActivity>.activityUpdates {
      if let card = CardPush.card(pushedAs: activity.attributes.cardID) { await fill(card) }
    }
  }

  private static func content(for card: Card) async throws
    -> ActivityContent<CardActivity.ContentState>
  {
    ActivityContent(
      state: try CardActivity.content(for: card, logo: card.drawnLogo ?? card.logo),
      staleDate: nil)
  }
}

extension Activity<CardActivity> {
  fileprivate nonisolated var cardID: Card.ID {
    CardPush.card(pushedAs: attributes.cardID) ?? attributes.cardID
  }
}
