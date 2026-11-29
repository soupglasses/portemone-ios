// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CardKit
import Cards
import SwiftUI
import UniformTypeIdentifiers

struct WalletView: View {
  @Environment(WalletModel.self) private var wallet
  @State private var isImporting = false
  @State private var isRefreshing = false

  var body: some View {
    @Bindable var wallet = wallet
    NavigationStack(path: $wallet.path) {
      content
        .navigationTitle("Portemoné")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
          ToolbarItem(placement: .primaryAction) {
            Menu("Add", systemImage: "plus") {
              Button("Add a card", systemImage: "creditcard", action: addCard)
              Button("Import Wallet pass", systemImage: "square.and.arrow.down") {
                isImporting = true
              }
            }
            .disabled(wallet.phase != .ready)
          }
          ToolbarSpacer(.fixed, placement: .primaryAction)
          ToolbarItem(placement: .primaryAction) {
            Button("Settings", systemImage: "gearshape") { wallet.sheet = .settings }
          }
        }
        .navigationDestination(for: Route.self) { route in
          switch route {
          case .card(let id):
            CardDetailView(id: id)
              .onAppear { wallet.card(id: id).map(wallet.opened) }
          case .inactiveCards: InactiveCardsView()
          }
        }
    }
    .fileImporter(isPresented: $isImporting, allowedContentTypes: [.pass]) { result in
      Task { await wallet.importPass(result) }
    }
  }

  private func addCard() { wallet.sheet = .editor(Card(), isNew: true) }

  @ViewBuilder private var content: some View {
    switch wallet.phase {
    case .loading: WalletPlaceholder()
    case .failed: LoadFailedView()
    case .ready where wallet.cards.isEmpty:
      ContentUnavailableView {
        Label("Add your first card", systemImage: "wallet.pass")
      } description: {
        Text(
          "Add a membership or import an Apple Wallet pass. Save store locations to have it appear when you arrive."
        )
      } actions: {
        Button(action: addCard) {
          Label("Add a card", systemImage: "plus")
            .font(.headline)
            .frame(maxWidth: 320, minHeight: 36)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.extraLarge)
        .tint(.brandFill)
      }
    case .ready: cards
    }
  }

  private var cards: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 12) {
        if !wallet.sections.nearby.isEmpty {
          SectionTitle("Nearby")
          NearbyDeck(cards: wallet.sections.nearby)
            .padding(.bottom, 16)
        }
        if !wallet.sections.other.isEmpty {
          if !wallet.sections.nearby.isEmpty { SectionTitle("Other cards") }
          ForEach(wallet.sections.other) { card in
            NavigationLink(value: Route.card(card.id)) {
              CardRow(card: card, distance: wallet.distance(to: card))
            }
            .buttonStyle(.card)
          }
        }
        if !wallet.sections.inactive.isEmpty {
          NavigationLink(value: Route.inactiveCards) {
            HStack {
              Label("Expired cards", systemImage: "archivebox")
              Spacer()
              Text(wallet.sections.inactive.count, format: .number).foregroundStyle(.secondary)
              Image(systemName: "chevron.forward")
                .font(.footnote.bold())
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 56)
            .background(
              Color(.secondarySystemBackground), in: .rect(cornerRadius: 24, style: .continuous))
          }
          .buttonStyle(.card)
          .padding(.top, 12)
        }
      }
      .padding(.horizontal, 20)
      .padding(.vertical, 12)
    }
    .onScrollPhaseChange { _, phase in
      if phase == .interacting { wallet.isListInUse = true }
    }
    .refreshable {
      isRefreshing = true
      await wallet.checkPresence()
      showCurrentPresence()
      isRefreshing = false
    }
    .overlay(alignment: .top) {
      // Over the list, so that its arrival moves nothing.
      if wallet.hasPendingPresence, !isRefreshing {
        Button("Nearby cards updated", systemImage: "arrow.clockwise", action: showCurrentPresence)
          .buttonStyle(.glass)
          .padding(.top, 8)
          .transition(.move(edge: .top).combined(with: .opacity))
      }
    }
    .animation(.smooth, value: wallet.hasPendingPresence)
    .animation(.smooth, value: wallet.sections)
    .animation(.smooth, value: wallet.position)
  }

  private func showCurrentPresence() {
    withAnimation(.smooth) { wallet.showCurrentPresence() }
  }
}

struct LoadFailedView: View {
  @Environment(WalletModel.self) private var wallet

  var body: some View {
    ContentUnavailableView {
      Label("Could not load cards", systemImage: "exclamationmark.triangle")
    } description: {
      Text("Your cards are still saved on this iPhone.")
    } actions: {
      Button("Try Again") { Task { await wallet.retry() } }
        .buttonStyle(.glassProminent).controlSize(.large).tint(.brandFill)
    }
  }
}

private struct InactiveCardsView: View {
  @Environment(WalletModel.self) private var wallet

  var body: some View {
    ScrollView {
      LazyVStack(spacing: 12) {
        ForEach(wallet.sections.inactive) { card in
          NavigationLink(value: Route.card(card.id)) { CardRow(card: card) }
            .buttonStyle(.card)
        }
      }
      .padding(20)
    }
    .navigationTitle("Expired cards")
    .navigationBarTitleDisplayMode(.inline)
  }
}

private struct SectionTitle: View {
  let title: LocalizedStringKey

  init(_ title: LocalizedStringKey) { self.title = title }

  var body: some View {
    Text(title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
  }
}

private struct NearbyDeck: View {
  let cards: [WalletSections.NearbyCard]
  @State private var selection: Card.ID?

  var body: some View {
    VStack(spacing: 10) {
      ScrollView(.horizontal) {
        // The gap spans both margins, so no neighbor's code shows beside the current one.
        LazyHStack(spacing: 40) {
          ForEach(cards) { nearby in
            NavigationLink(value: Route.card(nearby.id)) {
              CardFace(card: nearby.card).containerRelativeFrame(.horizontal)
            }
            .buttonStyle(.card)
            .accessibilityIdentifier("nearbyCard")
          }
        }
        .scrollTargetLayout()
      }
      .contentMargins(.horizontal, 20, for: .scrollContent)
      .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
      .scrollPosition(id: $selection)
      .scrollIndicators(.hidden)
      .frame(height: CardFace.height)
      .padding(.horizontal, -20)
      let current = cards.first { $0.id == selection } ?? cards.first
      if cards.count > 1 {
        HStack(spacing: 8) {
          ForEach(cards) { card in
            Circle()
              .fill(card.id == current?.id ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
              .frame(width: 8, height: 8)
          }
        }
        .accessibilityHidden(true)
      }
      if let store = current?.store {
        Label(store.name, systemImage: "location.fill")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .contentTransition(.opacity)
          .frame(maxWidth: .infinity)
      }
    }
    .animation(.smooth, value: selection)
  }
}

private struct WalletPlaceholder: View {
  var body: some View {
    ScrollView {
      VStack(spacing: 12) {
        ForEach(0..<4, id: \.self) { _ in
          CardRow(
            card: Card(
              brand: "Brand name", label: "Card", background: RGBColor(hex: 0x8E8E93),
              value: "0000000000"))
        }
      }
      .padding(.horizontal, 20)
    }
    .redacted(reason: .placeholder)
    .scrollDisabled(true)
    .accessibilityElement()
    .accessibilityLabel("Loading cards")
  }
}

extension UTType {
  static let pass = UTType(importedAs: "com.apple.pkpass", conformingTo: .data)
}

extension Binding {
  func isPresent<Wrapped>() -> Binding<Bool> where Value == Wrapped? {
    Binding<Bool> {
      wrappedValue != nil
    } set: {
      if !$0 { wrappedValue = nil }
    }
  }
}
