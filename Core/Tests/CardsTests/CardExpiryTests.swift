// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Cards
import Foundation
import Testing

struct CardExpiryTests {
  private let calendar: Calendar

  init() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Europe/Copenhagen"))
    self.calendar = calendar
  }

  private func date(_ month: Int, _ day: Int, hour: Int = 0) throws -> Date {
    try #require(
      calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour)))
  }

  @Test func `a card is usable until the end of its last valid day`() throws {
    var card = Card()
    card.setLastValidDay(try date(6, 10, hour: 15), in: calendar)
    let lastValidDay = try #require(card.lastValidDay(in: calendar))
    #expect(lastValidDay == (try date(6, 10)))
    #expect(card.isUsable(at: try date(6, 10, hour: 23)))
    #expect(!card.isUsable(at: try date(6, 11)))

    let expiresAt = card.expiresAt
    card.setLastValidDay(lastValidDay, in: calendar)
    #expect(card.expiresAt == expiresAt)
  }

  @Test func `the days that clocks change on end at midnight`() throws {
    for (month, day, hours) in [(3, 29, 23.0), (10, 25, 25.0)] {
      let start = try date(month, day)
      var card = Card()
      card.setLastValidDay(try date(month, day, hour: 12), in: calendar)
      #expect(card.expiresAt == start + hours * 3600)
      #expect(card.lastValidDay(in: calendar) == start)
    }
  }

  @Test func `a card without a last valid day does not expire`() throws {
    var card = Card(expiresAt: try date(6, 11))
    card.setLastValidDay(nil, in: calendar)
    #expect(card.expiresAt == nil)
    #expect(card.lastValidDay(in: calendar) == nil)
  }
}
