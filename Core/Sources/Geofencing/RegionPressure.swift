// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Foundation

/// How often store density makes the movement circle roll over.
public struct RegionPressure: Equatable, Codable, Sendable {
  public static let dailyLimit = 3
  static let window: TimeInterval = 24 * 60 * 60

  private var moves: [Date] = []

  public init() {}

  /// Long journeys also leave the region, but with wide circles that fewer stores nearby would not
  /// widen.
  public mutating func recordExit(of region: MonitoredRegion, at date: Date) {
    moves.removeAll { date.timeIntervalSince($0) >= Self.window }
    if region.isLimitedByDensity { moves.append(date) }
  }

  public func movesInLastDay(at date: Date) -> Int {
    moves.count { date.timeIntervalSince($0) < Self.window }
  }

  public func isHigh(at date: Date) -> Bool {
    movesInLastDay(at: date) > Self.dailyLimit
  }
}
