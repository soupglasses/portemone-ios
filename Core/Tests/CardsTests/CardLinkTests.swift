// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Cards
import Foundation
import Testing

@Test(arguments: [
  "B1946AC9", "pkpass:12:pass.a.b.c:12/34", "a b?c=d&e#f%2F", "1+1", "Låst Cykler",
]) func `a link leads to the card it was made for`(id: String) throws {
  #expect(CardLink.cardID(in: try #require(CardLink.url(for: id))) == id)
}

@Test(arguments: ["portemone://settings?id=1", "https://card?id=1", "file:///card?id=1"])
func `a link elsewhere leads to no card`(link: String) throws {
  #expect(CardLink.cardID(in: try #require(URL(string: link))) == nil)
}
