// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
#if canImport(Vision)
  import Vision

  /// A code that Vision read, as the format and value that draw it again.
  public struct ScannedCode: Equatable, Sendable {
    public let format: BarcodeFormat
    public let value: String

    /// The symbologies to look for, which are those a format draws.
    public static let symbologies = Array(formats.keys)

    // UPC-A has no symbology: Vision reads it as the EAN-13 with the same bars, which starts with
    // a zero. The variants of Code 39 and ITF that interpret a check character or full ASCII are
    // left out, because the plain ones read the characters that draw the same bars.
    private static let formats: [VNBarcodeSymbology: BarcodeFormat] = [
      .ean13: .ean13, .ean8: .ean8, .upce: .upcE, .code128: .code128, .code39: .code39,
      .code93: .code93, .i2of5: .itf, .itf14: .itf14, .codabar: .codabar, .qr: .qrCode,
      .aztec: .aztec, .pdf417: .pdf417, .dataMatrix: .dataMatrix,
    ]

    public init(format: BarcodeFormat, value: String) {
      self.format = format
      self.value = value
    }

    /// Nil for a code without text, or with a symbology that no format draws.
    public init?(_ observation: VNBarcodeObservation) {
      guard let format = Self.formats[observation.symbology],
        let value = observation.payloadStringValue
      else { return nil }
      // Vision reads an ITF-14 as the plain ITF with the same bars.
      let isITF14 = format == .itf && (try? BarcodeFormat.itf14.validate(value)) != nil
      self.init(format: isITF14 ? .itf14 : format, value: value)
    }
  }
#endif
