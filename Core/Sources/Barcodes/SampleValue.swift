// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved

extension BarcodeFormat {
  /// A value that shows what the format looks like.
  public var sampleValue: String? {
    switch self {
    case .none: nil
    case .ean13: "1234567890128"
    case .ean8: "12345670"
    case .upcA: "123456789012"
    case .upcE: "01234565"
    case .itf14: "12345678901231"
    case .codabar: "A1234567890B"
    case .code128, .code39, .code93, .itf, .qrCode, .aztec, .pdf417, .dataMatrix: "1234567890"
    }
  }
}
