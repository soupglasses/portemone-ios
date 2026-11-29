// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

public enum BarcodeFormat: String, Codable, CaseIterable, Sendable {
  case none = "NONE"
  case code128 = "CODE_128"
  case ean13 = "EAN_13"
  case qrCode = "QR_CODE"
  case pdf417 = "PDF_417"
  case aztec = "AZTEC"
  case code39 = "CODE_39"
  case code93 = "CODE_93"
  case ean8 = "EAN_8"
  case upcA = "UPC_A"
  case upcE = "UPC_E"
  case itf = "ITF"
  case itf14 = "ITF_14"
  case codabar = "CODABAR"
  case dataMatrix = "DATA_MATRIX"

  static let maximumLength = 4096

  /// Checks that the value can be drawn exactly as it is. A card without a code takes any value.
  public func validate(_ value: String) throws {
    guard value.utf16.count <= Self.maximumLength else { throw BarcodeError.tooLong }
    if self != .none { _ = try symbol(for: value) }
  }

  public func symbol(for value: String) throws -> BarcodeSymbol {
    if value.isEmpty { throw BarcodeError.empty }
    guard value.utf16.count <= Self.maximumLength else { throw BarcodeError.tooLong }
    let bytes = Array(value.utf8)
    return switch self {
    case .none: throw BarcodeError.unsupported
    case .code128: try Code128.symbol(for: bytes)
    case .ean13: try Retail.ean13(bytes)
    case .qrCode: try QRCode.symbol(for: bytes)
    case .pdf417: try PDF417.symbol(for: bytes)
    case .aztec: try Aztec.symbol(for: bytes)
    case .code39: try Code39.symbol(for: bytes)
    case .code93: try Code93.symbol(for: bytes)
    case .ean8: try Retail.ean8(bytes)
    case .upcA: try Retail.upcA(bytes)
    case .upcE: try Retail.upcE(bytes)
    case .itf: try Interleaved.itf(bytes)
    case .itf14: try Interleaved.itf14(bytes)
    case .codabar: try Codabar.symbol(for: bytes)
    case .dataMatrix: try DataMatrix.symbol(for: bytes)
    }
  }
}
