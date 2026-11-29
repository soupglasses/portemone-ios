// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Cards
import Geofencing
import MapKit
import SwiftUI

struct StoreEditor: View {
  private enum Search: Equatable {
    case idle
    case searching
    case found([MKMapItem])
    case empty
    case failed
  }

  let store: Store?
  let color: Color
  let onSave: (Store) -> Void
  let onDelete: () -> Void

  @Environment(ArrivalMonitor.self) private var arrivals
  @Environment(\.dismiss) private var dismiss
  @State private var name: String
  @State private var address: String?
  @State private var coordinate: Coordinate?
  @State private var radius: Double
  @State private var camera: MapCameraPosition
  @State private var visibleRegion: MKCoordinateRegion?
  @State private var query = ""
  @State private var isSearching = false
  @State private var search = Search.idle

  init(
    store: Store?, color: Color, onSave: @escaping (Store) -> Void,
    onDelete: @escaping () -> Void
  ) {
    self.store = store
    self.color = color
    self.onSave = onSave
    self.onDelete = onDelete
    _name = State(initialValue: store?.name ?? "")
    _address = State(initialValue: store?.address)
    _coordinate = State(initialValue: store?.coordinate)
    _radius = State(initialValue: store?.radius ?? Store.defaultRadius)
    _camera = State(
      initialValue: store.map { .region($0.region) } ?? .userLocation(fallback: .automatic))
  }

  var body: some View {
    NavigationStack {
      map
        .safeAreaInset(edge: .bottom) { controls }
        .overlay(alignment: .top) { results }
        .navigationTitle(store == nil ? "Add store" : "Edit store")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
          text: $query, isPresented: $isSearching,
          placement: .navigationBarDrawer(displayMode: .always),
          prompt: "Search an address or store"
        )
        .onSubmit(of: .search) { Task { await find() } }
        .onChange(of: query) { if query.isEmpty { search = .idle } }
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() }
          }
          ToolbarItem(placement: .confirmationAction) {
            Button("Save", systemImage: "checkmark", role: .confirm) { save() }
              .tint(.brandFill)
              .disabled(coordinate == nil || name.isBlank)
          }
        }
    }
    .interactiveDismissDisabled()
    .onAppear { arrivals.requestWhenInUse() }
  }

  private var map: some View {
    MapReader { proxy in
      Map(position: $camera, interactionModes: [.pan, .zoom]) {
        if let coordinate {
          StoreMapContent(
            store: Store(
              name: name.isEmpty ? String(localized: "Store") : name, coordinate: coordinate,
              radius: radius),
            color: color, isSelected: true)
        }
        UserAnnotation()
      }
      .mapControls {
        MapUserLocationButton()
        MapScaleView()
      }
      .onMapCameraChange { visibleRegion = $0.region }
      .onTapGesture { point in
        guard let tapped = proxy.convert(point, from: .local) else { return }
        coordinate = Coordinate(tapped)
        address = nil
      }
      .accessibilityLabel("Store map")
      .accessibilityAction(named: "Place store at map center") {
        guard let center = visibleRegion?.center else { return }
        coordinate = Coordinate(center)
        address = nil
      }
    }
  }

  private var controls: some View {
    VStack(alignment: .leading, spacing: 14) {
      Label(
        coordinate == nil ? "Tap the map to place the store" : "Tap the map to move the store",
        systemImage: "hand.tap"
      )
      .foregroundStyle(.secondary)
      TextField("Store name", text: $name)
        .textInputAutocapitalization(.words)
        .font(.headline)
      VStack(alignment: .leading, spacing: 4) {
        LabeledContent("Show card within") {
          Text(Measurement(value: radius, unit: UnitLength.meters), format: .radius)
            .monospacedDigit()
        }
        Slider(value: $radius, in: Store.radiusRange, step: 10) { Text("Show card within") }
          .accessibilityValue(
            Text(Measurement(value: radius, unit: UnitLength.meters), format: .radius))
      }
      if store != nil {
        Button("Delete store", systemImage: "trash", role: .destructive) {
          onDelete()
          dismiss()
        }
        .frame(maxWidth: .infinity)
      }
    }
    .padding(20)
    .glassEffect(in: .rect(cornerRadius: 32, style: .continuous))
    .padding(.horizontal, 12)
    .padding(.bottom, 8)
  }

  private var results: some View {
    Group {
      switch search {
      case .idle: EmptyView()
      case .searching: ProgressView("Searching")
      case .empty: Text("No results. Try a street and city.")
      case .failed: Text("Search unavailable. Use the map instead.")
      case .found(let items):
        VStack(alignment: .leading, spacing: 12) {
          ForEach(items, id: \.self) { item in
            Button {
              choose(item)
            } label: {
              VStack(alignment: .leading) {
                Text(item.name ?? query).foregroundStyle(.primary)
                if let address = item.address?.shortAddress {
                  Text(address).font(.footnote).foregroundStyle(.secondary)
                }
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              .contentShape(.rect)
            }
            .buttonStyle(.plain)
          }
        }
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity)
    .glassEffect(in: .rect(cornerRadius: 24, style: .continuous))
    .padding(.horizontal, 12)
    .opacity(search == .idle ? 0 : 1)
  }

  private func find() async {
    guard !query.isBlank else { return }
    search = .searching
    let request = MKLocalSearch.Request()
    request.naturalLanguageQuery = query
    if let visibleRegion { request.region = visibleRegion }
    do {
      let items = try await MKLocalSearch(request: request).start().mapItems
      search = items.isEmpty ? .empty : .found(Array(items.prefix(4)))
    } catch MKError.placemarkNotFound {
      search = .empty
    } catch {
      search = .failed
    }
  }

  private func choose(_ item: MKMapItem) {
    let chosen = Coordinate(item.location.coordinate)
    coordinate = chosen
    address = item.address?.shortAddress
    if name.isBlank { name = item.name ?? query }
    search = .idle
    query = ""
    isSearching = false
    withAnimation {
      camera = .region(Store(name: name, coordinate: chosen, radius: radius).region)
    }
  }

  private func save() {
    guard let coordinate else { return }
    onSave(
      Store(
        id: store?.id ?? UUID().uuidString,
        name: name.trimmingCharacters(in: .whitespacesAndNewlines), address: address,
        coordinate: coordinate, radius: radius))
    dismiss()
  }
}

extension FormatStyle where Self == Measurement<UnitLength>.FormatStyle {
  static var radius: Self {
    .measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number)
  }
}
