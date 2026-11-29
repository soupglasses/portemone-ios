// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import ActivityKit
import Barcodes
import Cards
import CryptoKit
import UIKit

public struct CardActivity: ActivityAttributes {
  public struct ContentState: Codable, Hashable, Sendable {
    /// With a small logo, or with none when the logo is in a file. A push starts a Live Activity
    /// without its card.
    fileprivate var content: FaceContent?
    /// The logo's file in the folder that the app shares with its widget. Every logo has its own
    /// name, so that a new one draws the card again.
    fileprivate var logoFile: String?

    public var face: FaceContent? {
      guard let logoFile, let logos = CardActivity.logos else { return content }
      var face = content
      face?.logo = try? Data(contentsOf: logos.appending(path: logoFile))
      return face
    }
  }

  /// The widest that a logo is drawn, in pixels.
  private static let logoEdge: CGFloat = 256
  private static let maximumSize = 4_096
  /// More detail than this does not show in a logo that is sent along.
  private static let logoLimit = 2_200

  public let cardID: Card.ID

  public init(cardID: Card.ID) { self.cardID = cardID }

  /// What to draw. A Live Activity that a push started has its card in the file that the app
  /// saved under its name, until the app fills it in.
  public func face(of state: ContentState) -> FaceContent {
    if let face = state.face { return face }
    // Whoever sends a push chooses the name, which must not lead to any other file.
    if UUID(uuidString: cardID) != nil, let pushed = Self.pushed,
      let data = try? Data(contentsOf: pushed.appending(path: "\(cardID).json")),
      let face = try? JSONDecoder().decode(ContentState.self, from: data).face
    {
      return face
    }
    return FaceContent(card: Card(id: cardID, format: .none), logo: nil)
  }

  /// The card, with its logo saved where the widget reads it. A build that is signed without the
  /// app group has no such place, and sends the largest logo that ActivityKit's limit leaves room
  /// for beside the code.
  public static func content(for card: Card, logo: Data?) throws -> ContentState {
    let withoutLogo = ContentState(content: FaceContent(card: card, logo: nil))
    guard let logo else { return withoutLogo }
    if let file = save(logo, for: card.id) {
      return ContentState(content: withoutLogo.content, logoFile: file)
    }
    let encoder = JSONEncoder()
    let used =
      try encoder.encode(CardActivity(cardID: card.id)).count
      + encoder.encode(withoutLogo).count + #","logo":"""#.utf8.count
    // Base64 takes four characters for three bytes, and JSON may escape some of them.
    let limit = min((maximumSize - used) * 7 / 10, logoLimit)
    guard limit > 0, let small = LogoImage.compact(logo, limit: limit) else { return withoutLogo }
    return ContentState(content: FaceContent(card: card, logo: small))
  }

  /// A push must not carry the card, and iOS does not always let the app fill it in afterwards. So
  /// the card is saved where the widget reads it, under a name that says nothing. A build that is
  /// signed without the app group has no such place.
  public static func save(_ card: Card, logo: Data?, pushedAs name: String) {
    guard let pushed else { return }
    let files = FileManager.default
    let shown = Set(Activity<CardActivity>.activities.map { "\($0.attributes.cardID).json" })
    for old in (try? files.contentsOfDirectory(atPath: pushed.path(percentEncoded: false))) ?? []
    where !shown.contains(old) {
      try? files.removeItem(at: pushed.appending(path: old))
    }
    do {
      try files.createDirectory(at: pushed, withIntermediateDirectories: true)
      // The Lock Screen draws the card while the iPhone is locked.
      try JSONEncoder().encode(content(for: card, logo: logo)).write(
        to: pushed.appending(path: "\(name).json"),
        options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    } catch {}
  }

  private static var logos: URL? { container?.appending(path: "Logos") }
  private static var pushed: URL? { container?.appending(path: "Pushed") }

  private static var container: URL? {
    group.flatMap(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:))
  }

  /// xtool renames the group when it signs, so the name comes from the provisioning profile. A
  /// build without a profile has the group that is named after the app.
  private static let group: String? = {
    let key = "com.apple.security.application-groups"
    if let profile = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
      let data = try? Data(contentsOf: profile),
      let start = data.firstRange(of: Data("<?xml".utf8)),
      let end = data.firstRange(of: Data("</plist>".utf8)),
      let plist = try? PropertyListSerialization.propertyList(
        from: data[start.lowerBound..<end.upperBound], format: nil) as? [String: Any],
      let groups = (plist["Entitlements"] as? [String: Any])?[key] as? [String]
    {
      return groups.first
    }
    guard var app = Bundle.main.bundleIdentifier else { return nil }
    if Bundle.main.bundleURL.pathExtension == "appex", let end = app.lastIndex(of: ".") {
      app = String(app[..<end])
    }
    return "group.\(app)"
  }()

  /// Nil when the logo cannot be shared.
  private static func save(_ logo: Data, for id: Card.ID) -> String? {
    guard let logos, let png = UIImage(data: logo)?.resized(longestEdge: logoEdge).pngData()
    else { return nil }
    let card = digest(of: Data(id.utf8))
    let name = "\(card)-\(digest(of: png)).png"
    let files = FileManager.default
    do {
      try files.createDirectory(at: logos, withIntermediateDirectories: true)
      for old in try files.contentsOfDirectory(atPath: logos.path(percentEncoded: false))
      where old.hasPrefix(card) && old != name {
        try? files.removeItem(at: logos.appending(path: old))
      }
      // The Lock Screen draws the card while the iPhone is locked.
      try png.write(
        to: logos.appending(path: name),
        options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
      return name
    } catch {
      return nil
    }
  }

  private static func digest(of data: Data) -> String {
    SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined()
  }
}

/// Everything a card face draws.
public struct FaceContent: Codable, Hashable, Sendable {
  public let name: String
  public let value: String
  public let format: BarcodeFormat
  public let background: RGBColor
  public let foreground: RGBColor
  /// Drawn for the background.
  public var logo: Data?

  public init(card: Card, logo: Data?) {
    name = card.name
    value = card.value
    format = card.format
    background = card.background
    foreground = card.foreground
    self.logo = logo
  }
}

extension Card {
  public var name: String { "\(brand) \(label)".trimmingCharacters(in: .whitespaces) }
}
