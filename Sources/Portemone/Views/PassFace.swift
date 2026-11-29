// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CardKit
import Cards
import SwiftUI

/// The card opened up, with its code at scanning size.
struct PassFace: View {
  let card: Card
  /// Whether the screen is at full brightness for a scanner. A tap on the code changes it.
  @Binding var isBright: Bool

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        CardHeader(card: card).accessibilityElement(children: .combine)
        if card.format != .none {
          Button {
            isBright.toggle()
          } label: {
            Image(systemName: isBright ? "sun.max.fill" : "sun.max")
              .font(.title3)
              .frame(width: 44, height: 44)
              .contentShape(.rect)
          }
          .buttonStyle(.plain)
          .foregroundStyle(Color(card.foreground))
          .padding(.trailing, 10)
          .accessibilityLabel("Full brightness")
          .accessibilityAddTraits(isBright ? .isSelected : [])
        }
      }
      if card.format != .none {
        code
          .padding(.vertical, card.format.isSquare ? 8 : 24)
          .frame(maxWidth: .infinity)
          .background(.white, in: .rect(cornerRadius: 24, style: .continuous))
          .onTapGesture { isBright.toggle() }
      }
    }
    .background(Color(card.background), in: .rect(cornerRadius: 24, style: .continuous))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("pass")
  }

  @ViewBuilder private var code: some View {
    let invalid: LocalizedStringResource =
      "This code cannot be shown. Choose Edit to see what is wrong and fix it."
    if card.format.isSquare {
      BarcodeView(
        card.value, format: card.format, quietModules: 2, invalid: invalid,
        tooWide: "This code is too dense to show here. Choose Edit and check its value."
      )
      .frame(maxWidth: 320)
      .aspectRatio(1, contentMode: .fit)
    } else {
      BarcodeView(
        card.value, format: card.format, invalid: invalid,
        tooWide:
          "This code is too wide to show here. Turn your iPhone sideways. If it still does not fit, choose Edit and check its value."
      )
      .frame(height: 160)
    }
  }
}
