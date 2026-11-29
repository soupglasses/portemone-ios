// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes
import Foundation
import Geofencing

public struct Card: Identifiable, Hashable, Codable, Sendable {
  public static let maximumStores = 10

  public let id: String
  public var brand: String
  public var label: String
  public var background: RGBColor
  public var foreground: RGBColor
  public var format: BarcodeFormat
  public var value: String
  public var stores: [Store]
  public var expiresAt: Date?
  public var isVoided: Bool
  public var details: String
  public var logo: Data?
  /// The logo as drawn on the card's color, where that differs.
  public var drawnLogo: Data?
  public var fields: [CardField]
  public var source: CardSource?

  public init(
    id: String = UUID().uuidString, brand: String = "", label: String = "",
    background: RGBColor = .teal, foreground: RGBColor? = nil,
    format: BarcodeFormat = .code128, value: String = "", stores: [Store] = [],
    expiresAt: Date? = nil, isVoided: Bool = false, details: String = "", logo: Data? = nil,
    drawnLogo: Data? = nil, fields: [CardField] = [], source: CardSource? = nil
  ) {
    self.id = id
    self.brand = brand
    self.label = label
    self.background = background
    self.foreground = foreground ?? background.readableForeground
    self.format = format
    self.value = value
    self.stores = stores
    self.expiresAt = expiresAt
    self.isVoided = isVoided
    self.details = details
    self.logo = logo
    self.drawnLogo = drawnLogo
    self.fields = fields
    self.source = source
  }

  public func isUsable(at date: Date) -> Bool {
    !isVoided && expiresAt.map { date < $0 } ?? true
  }

  public func lastValidDay(in calendar: Calendar) -> Date? {
    expiresAt.flatMap { calendar.dateInterval(of: .day, for: $0 - 1)?.start }
  }

  public mutating func setLastValidDay(_ day: Date?, in calendar: Calendar) {
    expiresAt = day.flatMap { calendar.dateInterval(of: .day, for: $0)?.end }
  }

  public func validate() throws(CardError) {
    if brand.isBlank { throw .missingBrand }
    if label.isBlank { throw .missingLabel }
    if stores.count > Self.maximumStores { throw .tooManyStores }
    if (try? format.validate(value)) == nil { throw .invalidCode }
  }
}

public enum CardError: Error, Equatable {
  case missingBrand
  case missingLabel
  case tooManyStores
  case invalidCode
}

public struct Store: Identifiable, Hashable, Codable, Sendable {
  public static let radiusRange = 50.0...1000.0
  public static let defaultRadius = 150.0

  public let id: String
  public var name: String
  public var address: String?
  public var coordinate: Coordinate
  public var radius: Double

  public init(
    id: String = UUID().uuidString, name: String, address: String? = nil,
    coordinate: Coordinate, radius: Double = defaultRadius
  ) {
    self.id = id
    self.name = name
    self.address = address
    self.coordinate = coordinate
    self.radius = min(max(radius, Self.radiusRange.lowerBound), Self.radiusRange.upperBound)
  }

  public var circle: StoreCircle { StoreCircle(id: id, center: coordinate, radius: radius) }
}

public struct CardField: Hashable, Codable, Sendable {
  public enum Section: String, Codable, Sendable, CaseIterable {
    case header, primary, secondary, auxiliary, back
  }

  public let key: String
  public let label: String
  public let value: String
  public let section: Section

  public init(key: String, label: String, value: String, section: Section) {
    self.key = key
    self.label = label
    self.value = value
    self.section = section
  }
}

public struct CardSource: Hashable, Codable, Sendable {
  public let issuer: String
  public let serialNumber: String

  public init(issuer: String, serialNumber: String) {
    self.issuer = issuer
    self.serialNumber = serialNumber
  }
}

extension String {
  public var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
