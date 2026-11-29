// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CardKit
import Cards
import Geofencing
import MapKit
import SwiftUI

/// Saved stores with the circles that make their card appear.
struct StoreMap: View {
  let stores: [Store]
  let color: Color
  /// Where the phone is, to start at the stores nearest to it.
  let position: Coordinate?

  private var nearest: Store? {
    guard let position else { return stores.first }
    return stores.min {
      position.distance(to: $0.coordinate) < position.distance(to: $1.coordinate)
    }
  }

  var body: some View {
    Map(
      initialPosition: nearest.map { .region(stores.region(around: $0.coordinate)) } ?? .automatic
    ) {
      ForEach(stores) { StoreMapContent(store: $0, color: color) }
    }
    .mapStyle(.standard(pointsOfInterest: .excludingAll))
  }
}

struct StoreMapContent: MapContent {
  let store: Store
  let color: Color
  var isSelected = false

  var body: some MapContent {
    MapCircle(center: store.location, radius: store.radius)
      .foregroundStyle(color.opacity(isSelected ? 0.3 : 0.15))
      .stroke(color, lineWidth: isSelected ? 3 : 1.5)
    Marker(store.name, systemImage: "storefront", coordinate: store.location)
      .tint(color)
      .tag(store.id)
  }
}

struct MapView: View {
  @Environment(WalletModel.self) private var wallet
  @Environment(ArrivalMonitor.self) private var arrivals
  @State private var camera = MapCameraPosition.automatic
  @State private var selection: Store.ID?

  var body: some View {
    NavigationStack {
      Map(position: $camera, selection: $selection) {
        ForEach(wallet.cards) { card in
          ForEach(card.stores) { store in
            StoreMapContent(
              store: store, color: Color(card.background), isSelected: store.id == selection)
          }
        }
        UserAnnotation()
      }
      .mapStyle(.standard(pointsOfInterest: .excludingAll))
      .mapControls {
        if arrivals.isLocationAllowed { MapUserLocationButton() }
        MapCompass()
      }
      .overlay {
        switch wallet.phase {
        case .loading: ProgressView()
        case .failed: LoadFailedView().background(.regularMaterial)
        case .ready where wallet.cards.allSatisfy(\.stores.isEmpty):
          ContentUnavailableView(
            "No stores yet", systemImage: "storefront",
            description: Text("Edit a card to add the stores where you use it.")
          )
          .background(.regularMaterial)
        case .ready: EmptyView()
        }
      }
      .safeAreaInset(edge: .bottom) { selected }
      .navigationTitle("Map")
      .navigationBarTitleDisplayMode(.inline)
      .animation(.smooth, value: selection)
      .onChange(of: wallet.phase, initial: true) {
        // Once, and not after the person has moved the map.
        guard wallet.phase == .ready, camera == .automatic else { return }
        let stores = wallet.cards.flatMap(\.stores)
        if let anchor = arrivals.lastKnownPosition ?? stores.first?.coordinate {
          camera = .region(stores.region(around: anchor))
        }
      }
      .onChange(of: selection) {
        guard let store = match?.store else { return }
        withAnimation { camera = .region(store.region) }
      }
    }
  }

  private var match: (card: Card, store: Store)? {
    for card in wallet.cards {
      if let store = card.stores.first(where: { $0.id == selection }) { return (card, store) }
    }
    return nil
  }

  @ViewBuilder private var selected: some View {
    if let match {
      VStack(alignment: .leading, spacing: 10) {
        Text(match.store.name).font(.headline)
        Button {
          Task { await wallet.present(match.card.id) }
        } label: {
          CardRow(card: match.card)
        }
        .buttonStyle(.card)
      }
      .padding(16)
      .glassEffect(in: .rect(cornerRadius: 32, style: .continuous))
      .padding(.horizontal, 16)
      .padding(.bottom, 8)
      .transition(.move(edge: .bottom).combined(with: .opacity))
    }
  }
}

extension Store {
  var location: CLLocationCoordinate2D { CLLocationCoordinate2D(coordinate) }

  var region: MKCoordinateRegion {
    MKCoordinateRegion(
      center: location, latitudinalMeters: radius * 4, longitudinalMeters: radius * 4)
  }

  var mapItem: MKMapItem {
    let item = MKMapItem(
      location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude),
      address: nil)
    item.name = name
    return item
  }
}

extension [Store] {
  /// The stores around a point, without those so far away that the map would show whole countries.
  func region(around anchor: Coordinate) -> MKCoordinateRegion {
    // With a margin, so that no store sits on the edge.
    let meters = anchor.mapRadius(fitting: map(\.circle)) * 2.4
    return MKCoordinateRegion(
      center: CLLocationCoordinate2D(anchor), latitudinalMeters: meters, longitudinalMeters: meters)
  }
}

extension CLLocationCoordinate2D {
  init(_ coordinate: Coordinate) {
    self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
  }
}

extension Coordinate {
  init(_ coordinate: CLLocationCoordinate2D) {
    self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
  }
}
