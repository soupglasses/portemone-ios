// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes
import Foundation
import Geofencing

public enum PassImportError: Error, Equatable {
  case packageTooLarge
  case expandsTooLarge
  case tooManyFiles
  case invalidPath
  case duplicateFile
  case directoryNotEmpty
  case damagedArchive
  case unsupportedArchive
  case missingPass
  case invalidPassText
  case malformedPass
  case unsupportedVersion
  case unsupportedStyle
  case missingField(String)
  case tooManyFields
  case invalidField
  case unsupportedBarcodeFormat
  case unsupportedBarcodeEncoding
  case invalidBarcodeMessage
  case tooManyLocations
  case invalidLocation
  case invalidRadius
  case invalidExpirationDate
  case invalidColor
  case invalidLocalization
  case invalidImage
  case invalidCard(CardError)
}

/// Reads an untrusted Apple Wallet pass without verifying its signature.
public enum PassImport {
  public static let maximumPackageSize = PassArchive.maximumPackageSize

  public static func card(
    from data: Data, languages: [String]
  ) throws(PassImportError) -> Card {
    let files = try PassArchive(data).files
    guard let json = files["pass.json"] else { throw .missingPass }
    guard let text = String(data: json, encoding: .utf8) else { throw .invalidPassText }
    guard case .object(let pass)? = try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    else { throw .malformedPass }

    let folders = languages.flatMap(folders)
    var strings: [String: String] = [:]
    if let localized = folders.lazy.compactMap({ files[$0 + "pass.strings"] }).first {
      strings = try PassStrings.parse(localized)
    }
    var card = try Parser(pass: pass, strings: strings).card()
    card.logo = try image("logo", in: files, folders: folders)
    if card.logo == nil { card.logo = try image("icon", in: files, folders: folders) }
    do throws(CardError) { try card.validate() } catch { throw .invalidCard(error) }
    return card
  }

  private static func folders(for language: String) -> [String] {
    let parts = language.split { $0 == "-" || $0 == "_" }
    var names = (1...max(parts.count, 1)).reversed().map {
      parts.prefix($0).joined(separator: "-")
    }
    if parts.count > 1 { names.insert("\(parts[0])_\(parts[parts.count - 1])", at: 1) }
    return names.map { $0 + ".lproj/" }
  }

  private static func image(
    _ name: String, in files: [String: Data], folders: [String]
  ) throws(PassImportError) -> Data? {
    for folder in folders + [""] {
      for scale in ["@3x", "@2x", ""] {
        guard let image = files["\(folder)\(name)\(scale).png"] else { continue }
        guard isReasonablePNG(image) else { throw .invalidImage }
        return image
      }
    }
    return nil
  }

  private static func isReasonablePNG(_ data: Data) -> Bool {
    let header = Array(data.prefix(24))
    guard header.count == 24,
      header.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
      header[12..<16].elementsEqual("IHDR".utf8)
    else { return false }
    let width = header[16..<20].reduce(0) { $0 << 8 | Int($1) }
    let height = header[20..<24].reduce(0) { $0 << 8 | Int($1) }
    return (1...4_000_000).contains(width) && (1...4_000_000).contains(height)
      && width * height <= 4_000_000
  }
}

private struct Parser {
  private static let styles = ["storeCard", "generic", "coupon", "eventTicket", "boardingPass"]
  private static let formats: [String: BarcodeFormat] = [
    "PKBarcodeFormatQR": .qrCode,
    "PKBarcodeFormatCode128": .code128,
    "PKBarcodeFormatPDF417": .pdf417,
    "PKBarcodeFormatAztec": .aztec,
    "PKBarcodeFormatEAN13": .ean13,
    "PKBarcodeFormatCode39": .code39,
    "PKBarcodeFormatCodabar": .codabar,
    "PKBarcodeFormatI2of5": .itf,
  ]

  let pass: [String: JSONValue]
  let strings: [String: String]

  func card() throws(PassImportError) -> Card {
    guard case .number(let version)? = pass["formatVersion"], Double(version) == 1 else {
      throw .unsupportedVersion
    }
    let contents = Self.styles.compactMap { pass[$0]?.object }
    guard contents.count == 1 else { throw .unsupportedStyle }
    _ = try required("teamIdentifier")
    let type = try required("passTypeIdentifier")
    let serial = try required("serialNumber")
    let organization = try required("organizationName")
    let description = try required("description")

    let barcode = try barcode()
    // The length keeps the pair unambiguous.
    let id = "pkpass:\(type.utf8.count):\(type):\(serial)"
    let logoText = localized(pass["logoText"])
    let caption = localized(barcode?.content["altText"])
    let details =
      caption.isBlank || [barcode?.message, description].contains(caption)
      ? description : "\(description)\n\n\(caption)"
    let voided = pass["voided"]?.text.lowercased()

    return Card(
      id: id, brand: organization, label: logoText.isBlank ? description : logoText,
      background: try color("backgroundColor") ?? .teal,
      foreground: try color("foregroundColor"),
      format: barcode?.format ?? .none, value: barcode?.message ?? "",
      stores: try stores(cardID: id, name: organization),
      expiresAt: try expiration(), isVoided: voided == "true",
      details: details, fields: try fields(contents[0]),
      source: CardSource(issuer: type, serialNumber: serial))
  }

  private func localized(_ value: JSONValue?) -> String {
    guard case .string(let text)? = value else { return value?.text ?? "" }
    return strings[text] ?? text
  }

  private func required(_ key: String) throws(PassImportError) -> String {
    let translates = key == "organizationName" || key == "description"
    guard case .string(let raw)? = pass[key] else { throw .missingField(key) }
    let text = translates ? strings[raw] ?? raw : raw
    if text.isBlank { throw .missingField(key) }
    return text
  }

  private func barcode() throws(PassImportError) -> (
    format: BarcodeFormat, message: String, content: [String: JSONValue]
  )? {
    let candidates = pass["barcodes"]?.array ?? pass["barcode"]?.object.map { [.object($0)] } ?? []
    if candidates.isEmpty { return nil }
    for candidate in candidates {
      guard let content = candidate.object else { throw .malformedPass }
      guard let format = Self.formats[content["format"]?.text ?? ""] else { continue }
      guard case .string(let message)? = content["message"], !message.isEmpty else {
        throw .invalidBarcodeMessage
      }
      switch content["messageEncoding"]?.text.lowercased() ?? "iso-8859-1" {
      case "utf-8", "utf8": break
      case "iso-8859-1", "iso8859-1", "latin1":
        guard message.unicodeScalars.allSatisfy({ $0.value < 256 }) else {
          throw .invalidBarcodeMessage
        }
      default: throw .unsupportedBarcodeEncoding
      }
      return (format, message, content)
    }
    throw .unsupportedBarcodeFormat
  }

  private func stores(cardID: String, name: String) throws(PassImportError) -> [Store] {
    let locations = pass["locations"]?.array ?? []
    guard locations.count <= Card.maximumStores else { throw .tooManyLocations }
    var radius = Store.defaultRadius
    if let distance = pass["maxDistance"] {
      guard let meters = Double(distance.text), meters.isFinite, meters > 0 else {
        throw .invalidRadius
      }
      radius = meters
    }
    var stores: [Store] = []
    for (index, location) in locations.enumerated() {
      guard let location = location.object,
        let latitude = Double(location["latitude"]?.text ?? ""),
        let longitude = Double(location["longitude"]?.text ?? ""),
        (-90...90).contains(latitude), (-180...180).contains(longitude)
      else { throw .invalidLocation }
      let text = localized(location["relevantText"])
      stores.append(
        Store(
          id: "\(cardID)/\(latitude)/\(longitude)/\(index)", name: text.isBlank ? name : text,
          coordinate: Coordinate(latitude: latitude, longitude: longitude), radius: radius))
    }
    return stores
  }

  private func fields(_ content: [String: JSONValue]) throws(PassImportError) -> [CardField] {
    var fields: [CardField] = []
    for section in CardField.Section.allCases {
      let values = content["\(section.rawValue)Fields"]?.array ?? []
      guard values.count <= 100 else { throw .tooManyFields }
      for value in values {
        guard let field = value.object, let key = field["key"]?.text, let content = field["value"],
          content.object == nil, content.array == nil
        else { throw .invalidField }
        fields.append(
          CardField(
            key: key, label: localized(field["label"]), value: localized(content),
            section: section))
      }
    }
    return fields
  }

  private func color(_ key: String) throws(PassImportError) -> RGBColor? {
    guard let value = pass[key] else { return nil }
    let pattern = /rgb\(\s*([0-9]{1,3})\s*,\s*([0-9]{1,3})\s*,\s*([0-9]{1,3})\s*\)/
    guard let match = value.text.wholeMatch(of: pattern)?.output,
      let red = UInt8(match.1), let green = UInt8(match.2), let blue = UInt8(match.3)
    else { throw .invalidColor }
    return RGBColor(red: red, green: green, blue: blue)
  }

  private func expiration() throws(PassImportError) -> Date? {
    guard let value = pass["expirationDate"] else { return nil }
    let pattern =
      /([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2})(:[0-9]{2})?(\.[0-9]{1,9})?(?:Z|([+-])([0-9]{2})(?::?([0-9]{2}))?)/
      .ignoresCase()
    guard let match = value.text.wholeMatch(of: pattern)?.output,
      match.2 != nil || match.3 == nil
    else { throw .invalidExpirationDate }
    let local = "\(match.1)\(match.2 ?? ":00")Z".uppercased()
    let hours = match.5.flatMap { Int($0) } ?? 0
    let minutes = match.6.flatMap { Int($0) } ?? 0
    guard let date = try? Date(local, strategy: .iso8601), date.formatted(.iso8601) == local,
      hours * 60 + minutes <= 18 * 60, minutes < 60
    else { throw .invalidExpirationDate }
    let offset = Double(hours * 3600 + minutes * 60) * (match.4 == "-" ? -1 : 1)
    return date + (Double("0\(match.3 ?? "")") ?? 0) - offset
  }
}

private enum JSONValue: Decodable {
  case object([String: JSONValue])
  case array([JSONValue])
  case string(String)
  case number(String)
  case bool(Bool)
  case null

  private struct Key: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
  }

  init(from decoder: any Decoder) throws {
    guard decoder.codingPath.count <= 32 else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Nested too deeply"))
    }
    if let container = try? decoder.container(keyedBy: Key.self) {
      var members: [String: JSONValue] = [:]
      for key in container.allKeys {
        let value = try container.decode(JSONValue.self, forKey: key)
        if case .null = value { continue }
        members[key.stringValue] = value
      }
      self = .object(members)
      return
    }
    if var container = try? decoder.unkeyedContainer() {
      var elements: [JSONValue] = []
      while !container.isAtEnd { elements.append(try container.decode(JSONValue.self)) }
      self = .array(elements)
      return
    }
    let container = try decoder.singleValueContainer()
    if container.decodeNil() {
      self = .null
    } else if let text = try? container.decode(String.self) {
      self = .string(text)
    } else if let bool = try? container.decode(Bool.self) {
      self = .bool(bool)
    } else {
      self = .number("\(try container.decode(Decimal.self))")
    }
  }

  var object: [String: JSONValue]? {
    if case .object(let members) = self { members } else { nil }
  }

  var array: [JSONValue]? {
    if case .array(let elements) = self { elements } else { nil }
  }

  var text: String {
    switch self {
    case .string(let text), .number(let text): text
    case .bool(let bool): "\(bool)"
    case .object, .array, .null: ""
    }
  }
}

private enum PassStrings {
  private enum Token {
    case string(String)
    case symbol(UInt16)

    var string: String? { if case .string(let text) = self { text } else { nil } }

    func isSymbol(_ character: Unicode.Scalar) -> Bool {
      if case .symbol(let unit) = self { UInt32(unit) == character.value } else { false }
    }
  }

  static func parse(_ data: Data) throws(PassImportError) -> [String: String] {
    let tokens = try tokens(in: Array(text(data).utf16))
    var strings: [String: String] = [:]
    var index = 0
    while index + 3 < tokens.count {
      if let key = tokens[index].string, tokens[index + 1].isSymbol("="),
        let value = tokens[index + 2].string, tokens[index + 3].isSymbol(";")
      {
        strings[key] = value
        index += 4
      } else {
        index += 1
      }
    }
    return strings
  }

  private static func text(_ data: Data) throws(PassImportError) -> String {
    let isUTF16 = data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
    guard let text = String(data: data, encoding: isUTF16 ? .utf16 : .utf8) else {
      throw .invalidLocalization
    }
    return text
  }

  private static func tokens(in units: [UInt16]) throws(PassImportError) -> [Token] {
    func isUnit(_ index: Int, _ character: Unicode.Scalar) -> Bool {
      index < units.count && UInt32(units[index]) == character.value
    }
    var tokens: [Token] = []
    var index = 0
    while index < units.count {
      if isUnit(index, "\"") {
        index += 1
        var string: [UInt16] = []
        while index < units.count, !isUnit(index, "\"") {
          if isUnit(index, "\\") {
            string.append(try escape(units, &index))
          } else {
            string.append(units[index])
            index += 1
          }
        }
        guard index < units.count else { throw .invalidLocalization }
        tokens.append(.string(String(decoding: string, as: UTF16.self)))
        index += 1
      } else if isUnit(index, "/"), isUnit(index + 1, "/") {
        while index < units.count, !isUnit(index, "\n"), !isUnit(index, "\r") { index += 1 }
      } else if isUnit(index, "/"), isUnit(index + 1, "*") {
        index += 2
        while index < units.count, !(isUnit(index, "*") && isUnit(index + 1, "/")) { index += 1 }
        index += 2
      } else {
        if Unicode.Scalar(units[index])?.properties.isWhitespace != true {
          tokens.append(.symbol(units[index]))
        }
        index += 1
      }
    }
    return tokens
  }

  private static func escape(
    _ units: [UInt16], _ index: inout Int
  ) throws(PassImportError) -> UInt16 {
    guard index + 1 < units.count else { throw .invalidLocalization }
    let escaped = units[index + 1]
    index += 2
    switch Unicode.Scalar(escaped) {
    case "n": return 0x0A
    case "r": return 0x0D
    case "t": return 0x09
    case "U", "u":
      guard index + 4 <= units.count,
        let unit = UInt16(String(decoding: units[index..<index + 4], as: UTF16.self), radix: 16)
      else { throw .invalidLocalization }
      index += 4
      return unit
    default: return escaped
    }
  }
}
