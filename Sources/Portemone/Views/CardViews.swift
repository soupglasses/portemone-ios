// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CardKit
import Cards
import SwiftUI

extension CardFace {
  /// The Lock Screen face in the card's own colors.
  init(card: Card, invalid: LocalizedStringResource = "Open card to scan") {
    self.init(
      FaceContent(card: card, logo: card.drawnLogo ?? card.logo), cornerRadius: 24,
      invalid: invalid)
  }
}

/// The top of a card, the same whether the card is closed or open.
struct CardHeader<Accessory: View>: View {
  let card: Card
  @ViewBuilder var accessory: Accessory

  var body: some View {
    HStack(spacing: 14) {
      LogoView(data: card.drawnLogo ?? card.logo, size: 44)
      VStack(alignment: .leading, spacing: 4) {
        Text(card.name).font(.headline).lineLimit(2)
        if !card.value.isEmpty {
          Text(card.value).font(.subheadline.monospacedDigit()).lineLimit(1)
            .truncationMode(.middle)
        }
      }
      Spacer(minLength: 0)
      accessory
    }
    .foregroundStyle(Color(card.foreground))
    .padding(.horizontal, 18)
    .padding(.vertical, 16)
    .frame(minHeight: 84)
  }
}

extension CardHeader where Accessory == EmptyView {
  init(card: Card) {
    self.init(card: card) {}
  }
}

struct CardRow: View {
  let card: Card
  /// How far the card's nearest store is.
  var distance: Measurement<UnitLength>?

  var body: some View {
    CardHeader(card: card) {
      if let distance {
        Text(distance, format: .measurement(width: .abbreviated, usage: .road))
          .font(.subheadline.monospacedDigit())
          .opacity(0.85)
          .transition(.opacity)
      }
    }
    .background(
      Color(card.background), in: .rect(cornerRadius: 24, style: .continuous)
    )
    .accessibilityElement(children: .combine)
  }
}

struct CardButtonStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .contentShape(.rect(cornerRadius: 24, style: .continuous))
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
      .opacity(configuration.isPressed ? 0.9 : 1)
      .animation(.snappy(duration: 0.2), value: configuration.isPressed)
  }
}

extension ButtonStyle where Self == CardButtonStyle {
  static var card: Self { Self() }
}
