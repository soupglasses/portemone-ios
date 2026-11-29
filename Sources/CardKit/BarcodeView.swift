// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes
import SwiftUI

/// Black modules on whole pixels. The caller provides the white background.
public struct BarcodeView: View {
  private let value: String
  private let format: BarcodeFormat
  private let quietModules: Int?
  private let invalid: LocalizedStringResource
  private let tooWide: LocalizedStringResource
  private let symbol: BarcodeSymbol?
  @Environment(\.displayScale) private var displayScale

  /// `quietModules` replaces the standard's quiet zone on every side. The messages take the place
  /// of a code that cannot be drawn, or not at this size.
  public init(
    _ value: String, format: BarcodeFormat, quietModules: Int? = nil,
    invalid: LocalizedStringResource = "Open card to scan",
    tooWide: LocalizedStringResource = "Open card to scan"
  ) {
    self.invalid = invalid
    self.tooWide = tooWide
    self.value = value
    self.format = format
    // Aztec requires no quiet zone, but scanners find it more reliably with one.
    self.quietModules = quietModules ?? (format == .aztec ? 4 : nil)
    symbol = try? format.symbol(for: value)
  }

  public var body: some View {
    if let symbol {
      GeometryReader { geometry in
        let unit = modulePixels(of: symbol, in: geometry.size)
        if unit >= 1 {
          Canvas { context, size in draw(symbol, unit: unit, in: &context, size: size) }
            .accessibilityElement()
            .accessibilityLabel(Text("Barcode"))
            .accessibilityValue(value)
            .accessibilityAddTraits(.isImage)
            .accessibilityIdentifier("barcode")
        } else {
          message(tooWide)
        }
      }
    } else {
      message(invalid)
    }
  }

  private func message(_ text: LocalizedStringResource) -> some View {
    Text(text)
      .font(.subheadline)
      .multilineTextAlignment(.center)
      .minimumScaleFactor(0.6)
      .foregroundStyle(.black)
      .padding(12)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var left: Int { quietModules ?? symbol?.quietZone.leading ?? 0 }
  private var right: Int { quietModules ?? symbol?.quietZone.trailing ?? 0 }

  private func modulePixels(of symbol: BarcodeSymbol, in size: CGSize) -> CGFloat {
    let vertical =
      quietModules.map { $0 * 2 } ?? symbol.quietZone.top + symbol.quietZone.bottom
    let fittingWidth = size.width * displayScale / CGFloat(symbol.width + left + right)
    let fittingHeight =
      symbol.kind == .linear
      ? .infinity : size.height * displayScale / CGFloat(symbol.height + vertical)
    return floor(min(fittingWidth, fittingHeight))
  }

  private func draw(
    _ symbol: BarcodeSymbol, unit: CGFloat, in context: inout GraphicsContext, size: CGSize
  ) {
    let pixels = (width: size.width * displayScale, height: size.height * displayScale)
    let x = floor((pixels.width - unit * CGFloat(symbol.width + left + right)) / 2)
    let originX = x + unit * CGFloat(left)
    let barHeight = symbol.kind == .linear ? floor(pixels.height) : unit
    let originY =
      symbol.kind == .linear ? 0 : floor((pixels.height - unit * CGFloat(symbol.height)) / 2)
    var path = Path()
    for row in 0..<symbol.height {
      for column in 0..<symbol.width where symbol[column, row] {
        path.addRect(
          CGRect(
            x: (originX + CGFloat(column) * unit) / displayScale,
            y: (originY + CGFloat(row) * unit) / displayScale,
            width: unit / displayScale, height: barHeight / displayScale))
      }
    }
    context.fill(path, with: .color(.black), style: FillStyle(antialiased: false))
  }
}
