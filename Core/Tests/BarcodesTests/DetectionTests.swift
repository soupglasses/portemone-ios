// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
#if canImport(Vision)
  import Barcodes
  import CoreGraphics
  import Foundation
  import Testing
  import Vision

  /// Every code is drawn and read back with Vision, which also reads the codes in front of the
  /// camera.
  struct DetectionTests {
    @Test(arguments: BarcodeFormat.allCases.filter { $0 != .none })
    func `the sample of every format is detected with its format`(format: BarcodeFormat) throws {
      let sample = try #require(format.sampleValue)
      // UPC-A is read as the EAN-13 with the same bars.
      let expected =
        format == .upcA
        ? ScannedCode(format: .ean13, value: "0" + sample)
        : ScannedCode(format: format, value: sample)
      let detected = try detect(format.symbol(for: sample))
      #expect(detected == [expected])
    }
  }

  private func detect(_ symbol: BarcodeSymbol) throws -> [ScannedCode] {
    let image = SymbolImage(symbol, margin: 4)
    let provider = try #require(CGDataProvider(data: Data(image.pixels) as CFData))
    let picture = try #require(
      CGImage(
        width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 8,
        bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider,
        decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    let request = VNDetectBarcodesRequest()
    request.symbologies = ScannedCode.symbologies
    try VNImageRequestHandler(cgImage: picture).perform([request])
    return (request.results ?? []).compactMap(ScannedCode.init)
  }
#endif
