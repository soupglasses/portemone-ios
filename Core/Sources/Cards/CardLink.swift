// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Foundation

/// The URL with which a Live Activity opens its card.
public enum CardLink {
  public static func url(for id: Card.ID) -> URL? {
    var components = URLComponents()
    components.scheme = "portemone"
    components.host = "card"
    components.queryItems = [URLQueryItem(name: "id", value: id)]
    return components.url
  }

  public static func cardID(in url: URL) -> Card.ID? {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
      components.scheme == "portemone", components.host == "card"
    else { return nil }
    return components.queryItems?.first { $0.name == "id" }?.value
  }
}
