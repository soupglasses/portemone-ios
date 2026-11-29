// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CardKit
import Cards
import SwiftUI
import UserNotifications

/// The arrival notification. iOS does not let an app woken by a geofence start a Live Activity.
struct CardNotifier {
  static let cardIDKey = "card"
  private static let contentKey = "content"
  private static let identifier = "nearby-card"

  func requestAuthorization() async {
    _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
  }

  func authorization() async -> UNAuthorizationStatus {
    await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
  }

  func show(_ nearby: WalletSections.NearbyCard?, isQuiet: Bool = false) async {
    let center = UNUserNotificationCenter.current()
    guard let nearby else {
      center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
      center.removeDeliveredNotifications(withIdentifiers: [Self.identifier])
      return
    }
    // Keep the card already on the Lock Screen while its store is still near.
    if await delivered()?[Self.cardIDKey] as? String != nearby.card.id {
      await post(nearby, isQuiet: isQuiet)
    }
  }

  /// Follows edits of the card that is shown.
  func update(_ nearby: WalletSections.NearbyCard) async {
    let delivered = await delivered()
    guard
      delivered?[Self.cardIDKey] as? String != nearby.card.id
        || delivered?[Self.contentKey] as? String != Self.content(of: nearby)
    else { return }
    await post(nearby)
  }

  /// Has iOS report when the person clears the notification.
  func registerCategory() {
    UNUserNotificationCenter.current().setNotificationCategories([
      UNNotificationCategory(
        identifier: Self.identifier, actions: [], intentIdentifiers: [],
        options: .customDismissAction)
    ])
  }

  private func delivered() async -> [AnyHashable: Any]? {
    await UNUserNotificationCenter.current().deliveredNotifications()
      .first { $0.request.identifier == Self.identifier }?.request.content.userInfo
  }

  private static func content(of nearby: WalletSections.NearbyCard) -> String {
    [nearby.card.name, nearby.card.format.rawValue, nearby.card.value, nearby.store.name]
      .joined(separator: "\n")
  }

  private func post(_ nearby: WalletSections.NearbyCard, isQuiet: Bool = false) async {
    let content = UNMutableNotificationContent()
    content.title = nearby.card.name
    content.body = String(localized: "Tap to show your card at \(nearby.store.name)")
    content.userInfo = [Self.cardIDKey: nearby.card.id, Self.contentKey: Self.content(of: nearby)]
    content.categoryIdentifier = Self.identifier
    content.interruptionLevel = isQuiet ? .passive : .active
    if let attachment = attachment(for: nearby.card) { content.attachments = [attachment] }
    try? await UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil))
  }

  private func attachment(for card: Card) -> UNNotificationAttachment? {
    guard card.format != .none else { return nil }
    let renderer = ImageRenderer(
      content: BarcodeView(card.value, format: card.format)
        .frame(width: 360, height: card.format.isSquare ? 360 : 180)
        .background(.white))
    renderer.scale = 3
    guard let data = renderer.uiImage?.pngData() else { return nil }
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).png")
    do {
      try data.write(to: file, options: .completeFileProtectionUntilFirstUserAuthentication)
      return try UNNotificationAttachment(identifier: "code", url: file)
    } catch {
      return nil
    }
  }
}
