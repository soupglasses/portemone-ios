// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Cards
import SwiftUI

struct RootView: View {
  @Environment(WalletModel.self) private var wallet

  var body: some View {
    @Bindable var wallet = wallet
    TabView(selection: $wallet.selectedTab) {
      Tab("Cards", systemImage: "wallet.pass", value: .cards) { WalletView() }
      Tab("Map", systemImage: "map", value: .map) { MapView() }
    }
    .tabBarMinimizeBehavior(.onScrollDown)
    .sheet(item: $wallet.sheet, onDismiss: wallet.sheetDismissed) { sheet in
      switch sheet {
      case .settings: SettingsView()
      case .editor(let card, let isNew): CardEditor(card: card, isNew: isNew).tint(.brand)
      }
    }
    .alert(
      "Could not import this pass", isPresented: $wallet.importError.isPresent(),
      presenting: wallet.importError
    ) { _ in
    } message: {
      Text($0)
    }
  }
}
