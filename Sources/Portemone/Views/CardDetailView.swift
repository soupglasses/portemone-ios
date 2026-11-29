// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CardKit
import Cards
import MapKit
import SwiftUI

struct CardDetailView: View {
  let id: Card.ID
  @Environment(WalletModel.self) private var wallet
  @State private var isCodeVisible = false
  @State private var isBright = false
  @State private var isConfirmingDelete = false
  @State private var deleteFailed = false
  @State private var activityFailed = false

  var body: some View {
    if let card = wallet.card(id: id) {
      detail(card)
    } else {
      ContentUnavailableView("Card not found", systemImage: "wallet.pass")
    }
  }

  private func detail(_ card: Card) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        PassFace(card: card, isBright: $isBright)
          .onScrollVisibilityChange(threshold: 0.5) { isCodeVisible = $0 }
        if let status = card.statusText {
          Label(status, systemImage: "exclamationmark.circle")
        }
        stores(of: card)
        if !card.details.isEmpty { section("About") { Text(card.details) } }
        ForEach(CardField.Section.allCases, id: \.self) { group in
          let fields = card.fields.filter { $0.section == group }
          if !fields.isEmpty {
            section(group.title) {
              ForEach(fields, id: \.self) { field in
                LabeledContent(field.label, value: field.value)
              }
            }
          }
        }
      }
      .padding(20)
    }
    .scannerBrightness(isBright && isCodeVisible && wallet.sheet == nil && card.format != .none)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("Edit") { wallet.sheet = .editor(card, isNew: false) }
      }
      ToolbarItem(placement: .secondaryAction) {
        Button("Show on Lock Screen", systemImage: "lock.iphone") {
          Task {
            do {
              try await wallet.activities.show(card)
            } catch {
              activityFailed = true
            }
          }
        }
      }
      ToolbarItem(placement: .secondaryAction) {
        Button("Delete card", systemImage: "trash", role: .destructive) {
          isConfirmingDelete = true
        }
      }
    }
    .tint(.primary)
    .confirmationDialog(
      "Delete \(card.name)?", isPresented: $isConfirmingDelete, titleVisibility: .visible
    ) {
      Button("Delete", role: .destructive) {
        Task {
          do { try await wallet.delete(card) } catch { deleteFailed = true }
        }
      }
    } message: {
      Text("Deletes this card and its locations. This can't be undone.")
    }
    .alert("Could not delete the card", isPresented: $deleteFailed) {}
    .alert("Could not show the card on the Lock Screen", isPresented: $activityFailed) {
    } message: {
      Text("Allow Live Activities for Portemoné in Settings. Very long codes do not fit there.")
    }
  }

  @ViewBuilder private func stores(of card: Card) -> some View {
    section("Stores") {
      if card.stores.isEmpty {
        Text("No saved locations. Add one in Edit card.").foregroundStyle(.secondary)
      } else {
        StoreMap(
          stores: card.stores, color: Color(card.background),
          position: wallet.arrivals.lastKnownPosition
        )
        .frame(height: 180)
        .clipShape(.rect(cornerRadius: 16, style: .continuous))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        ForEach(card.stores) { store in
          Button {
            store.mapItem.openInMaps()
          } label: {
            LabeledContent {
              Image(systemName: "arrow.triangle.turn.up.right.circle")
            } label: {
              Text(store.name)
              if let address = store.address { Text(address) }
            }
          }
          .tint(.primary)
          .accessibilityHint("Opens in Maps")
        }
      }
    }
  }

  private func section(
    _ title: LocalizedStringKey, @ViewBuilder content: () -> some View
  ) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(title).font(.headline).accessibilityAddTraits(.isHeader)
      content()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

extension Card {
  fileprivate var statusText: LocalizedStringKey? {
    if isVoided { return "No longer valid" }
    return isUsable(at: .now) ? nil : "Expired"
  }
}

extension CardField.Section {
  fileprivate var title: LocalizedStringKey {
    switch self {
    case .header: "Header"
    case .primary: "Primary"
    case .secondary: "Details"
    case .auxiliary: "More details"
    case .back: "Information"
    }
  }
}
