// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import Barcodes
import CardKit
import Cards
import PhotosUI
import SwiftUI

struct CardEditor: View {
  private enum Field { case brand, label, value }

  private struct StoreDraft: Identifiable {
    let id = UUID()
    let store: Store?
  }

  private struct DrawnLogoID: Hashable {
    let artwork: LogoArtwork.ID?
    let color: RGBColor
  }

  let isNew: Bool
  private let original: Card
  @Environment(WalletModel.self) private var wallet
  @Environment(\.dismiss) private var dismiss
  @State private var card: Card
  @State private var artwork: LogoArtwork?
  @State private var drawnLogo: Data?
  @State private var customColor: RGBColor?
  @State private var logoFailed = false
  @State private var isChoosingColor = false
  /// Missing values are only pointed out once the person tries to save.
  @State private var hasTriedToSave = false
  @State private var saveFailed = false
  @State private var logoItem: PhotosPickerItem?
  @State private var logoLoad: Task<Void, Never>?
  @State private var storeDraft: StoreDraft?
  @State private var isSaving = false
  @State private var isConfirmingDiscard = false
  @State private var isScanning = false
  @State private var scanned: ScannedCode?
  @FocusState private var focus: Field?

  init(card: Card, isNew: Bool) {
    original = card
    self.isNew = isNew
    _card = State(initialValue: card)
    _drawnLogo = State(initialValue: card.drawnLogo)
  }

  var body: some View {
    NavigationStack {
      ScrollViewReader { scroll in
        Form {
          Section {
            CardFace(card: preview, invalid: "Enter a valid code to preview it")
              .listRowInsets(EdgeInsets())
              .listRowBackground(Color.clear)
              .id("card")
          }
          .listSectionMargins(.bottom, 12)
          appearance
          details
          code
          storesSection
          expiry
        }
        .onChange(of: isChoosingColor) {
          // Anchored to the bottom, the first row scrolls all the way up.
          if isChoosingColor { withAnimation { scroll.scrollTo("card", anchor: .bottom) } }
        }
      }
      .navigationTitle(isNew ? "Add card" : "Edit card")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel", systemImage: "xmark", role: .cancel) {
            if card == original { dismiss() } else { isConfirmingDiscard = true }
          }
          .confirmationDialog("Discard changes?", isPresented: $isConfirmingDiscard) {
            Button("Discard changes", role: .destructive) { dismiss() }
          }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save", systemImage: "checkmark", role: .confirm) { Task { await save() } }
            .tint(.brandFill)
            .disabled(isSaving)
        }
      }
      .alert("Could not save the card", isPresented: $saveFailed) {
      } message: {
        Text(
          "Your changes are still here. Free up some storage if this iPhone is full, then try again."
        )
      }
      .sheet(item: $storeDraft) { draft in
        StoreEditor(store: draft.store, color: Color(card.background)) { saved in
          if let index = card.stores.firstIndex(where: { $0.id == saved.id }) {
            card.stores[index] = saved
          } else {
            card.stores.append(saved)
          }
        } onDelete: {
          card.stores.removeAll { $0.id == draft.store?.id }
        }
      }
      .sheet(isPresented: $isScanning) {
        CodeScanner { code in
          card.value = code.value
          card.format = code.format
          scanned = code
          isScanning = false
        }
      }
      .sensoryFeedback(.success, trigger: scanned)
      .onChange(of: logoItem) {
        logoLoad?.cancel()
        logoFailed = false
        logoLoad = logoItem.map { item in Task { await loadLogo(item) } }
      }
      .task(id: card.logo) {
        guard let logo = card.logo else {
          artwork = nil
          return
        }
        guard artwork == nil else { return }
        let found = await LogoArtwork.load(logo)
        if !Task.isCancelled { artwork = found }
      }
      .task(id: DrawnLogoID(artwork: artwork?.id, color: drawnColor)) {
        guard let artwork else { return }
        if let choice = artwork.choices[drawnColor] {
          drawnLogo = choice
          return
        }
        let drawn = await artwork.image(on: drawnColor)
        if !Task.isCancelled { drawnLogo = drawn }
      }
    }
    .interactiveDismissDisabled(card != original)
    .onChange(of: card != original || storeDraft != nil, initial: true) { _, isUnsaved in
      wallet.hasUnsavedEdits = isUnsaved
    }
  }

  private var details: some View {
    Section("Card") {
      FieldRow("Issuer") {
        TextField("Issuer", text: $card.brand, prompt: Text("Shop or club"))
          .accessibilityLabel("Issuer")
          .focused($focus, equals: .brand)
          .textInputAutocapitalization(.words)
      }
      if hasTriedToSave, card.brand.isBlank { FieldProblem(Self.missingBrand) }
      FieldRow("Label") {
        TextField("Label", text: $card.label, prompt: Text("Member"))
          .accessibilityLabel("Label")
          .focused($focus, equals: .label)
          .textInputAutocapitalization(.words)
      }
      if hasTriedToSave, card.label.isBlank { FieldProblem(Self.missingLabel) }
      TextField("Description (optional)", text: $card.details, axis: .vertical)
    }
  }

  private var code: some View {
    let problem =
      card.value.isEmpty && !hasTriedToSave ? nil : CodeProblem(card.value, as: card.format)
    // While the person is still typing the digits.
    let digitsTyped = focus == .value && !hasTriedToSave ? problem?.missingDigits : nil
    let shown = digitsTyped == nil ? problem : nil
    return Section {
      if CodeScanner.isSupported {
        Button("Scan code", systemImage: "barcode.viewfinder") { isScanning = true }
      }
      FieldRow("Number") {
        TextField("Code value", text: $card.value, prompt: Text("As on the card"))
          .accessibilityLabel("Code value")
          .focused($focus, equals: .value)
          .autocorrectionDisabled()
          .textInputAutocapitalization(.never)
          .monospaced()
      }
      if let shown {
        CodeProblemView(problem: shown, value: $card.value, format: $card.format)
      }
      NavigationLink {
        FormatPicker(selection: $card.format)
      } label: {
        LabeledContent("Code format") { Text(card.format.title) }
      }
    } header: {
      Text("Code")
    } footer: {
      if let digitsTyped {
        Text("\(card.value.count) of \(digitsTyped) digits")
      } else if shown == nil {
        Text("Leading zeroes and spaces are kept exactly as you enter them.")
      }
    }
  }

  private var appearance: some View {
    let logoTitle = String(localized: card.logo == nil ? "Choose logo" : "Change logo")
    return Section {
      HStack {
        PhotosPicker(selection: $logoItem, matching: .images) {
          Label(logoTitle, systemImage: "photo")
        }
        Spacer()
        if card.logo != nil {
          Button("Remove logo", systemImage: "trash", role: .destructive) {
            logoLoad?.cancel()
            logoItem = nil
            card.logo = nil
            artwork = nil
            drawnLogo = nil
          }
          .labelStyle(.iconOnly)
          .buttonStyle(.borderless)
        }
      }
      if logoFailed {
        FieldProblem("This image could not be read. Choose another photo, or a screenshot of it.")
      }
      CardColorPicker(
        hasLogo: card.logo != nil, artwork: artwork, customLogo: drawnLogo, selection: color,
        custom: $customColor, isChoosingCustom: $isChoosingColor
      )
      .listRowInsets(EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14))
    }
  }

  private var color: Binding<RGBColor> {
    Binding {
      card.background
    } set: {
      card.background = $0
      card.foreground = $0.readableForeground
    }
  }

  /// While one of the artwork's choices is selected, the picker still offers the custom color.
  private var drawnColor: RGBColor {
    if artwork?.choices[card.background] == nil { return card.background }
    return customColor ?? card.background
  }

  private var storesSection: some View {
    Section {
      ForEach(card.stores) { store in
        Button {
          storeDraft = StoreDraft(store: store)
        } label: {
          LabeledContent {
            Text(Measurement(value: store.radius, unit: UnitLength.meters), format: .radius)
          } label: {
            Text(store.name)
            if let address = store.address { Text(address) }
          }
        }
        .tint(.primary)
      }
      .onDelete { card.stores.remove(atOffsets: $0) }
      if card.stores.count < Card.maximumStores {
        Button("Add store", systemImage: "plus") { storeDraft = StoreDraft(store: nil) }
      }
    } header: {
      Text("Stores")
    } footer: {
      Text("The card appears when you are near one of its stores.")
    }
  }

  private var expiry: some View {
    Section {
      Toggle("Expires", isOn: hasExpiry)
      if card.expiresAt != nil {
        DatePicker("Last valid day", selection: lastValidDay, displayedComponents: .date)
      }
    }
  }

  private var hasExpiry: Binding<Bool> {
    Binding {
      card.expiresAt != nil
    } set: {
      card.setLastValidDay($0 ? .now : nil, in: .current)
    }
  }

  private var lastValidDay: Binding<Date> {
    Binding {
      card.lastValidDay(in: .current) ?? .now
    } set: {
      card.setLastValidDay($0, in: .current)
    }
  }

  private func loadLogo(_ item: PhotosPickerItem) async {
    guard let data = try? await item.loadTransferable(type: Data.self),
      let logo = await LogoImage.prepared(from: data)
    else {
      if !Task.isCancelled { logoFailed = true }
      return
    }
    let found = await LogoArtwork.load(logo)
    guard !Task.isCancelled else { return }
    let colors = found?.colors ?? []
    let first = colors.first { $0 != .white && $0 != .black } ?? colors.first
    if let first { color.wrappedValue = first }
    drawnLogo = found?.choices[card.background]
    artwork = found
    card.logo = logo
  }

  private var preview: Card {
    var card = card
    card.drawnLogo = card.logo == nil ? nil : artwork?.choices[card.background] ?? drawnLogo
    return card
  }

  private func save() async {
    isSaving = true
    defer { isSaving = false }
    hasTriedToSave = true
    do {
      try await wallet.save(card)
      dismiss()
    } catch CardError.missingBrand {
      point(to: .brand, Self.missingBrand)
    } catch CardError.missingLabel {
      point(to: .label, Self.missingLabel)
    } catch CardError.invalidCode {
      if let problem = CodeProblem(card.value, as: card.format) {
        point(to: .value, problem.message)
      }
    } catch {
      saveFailed = true
    }
  }

  private static let missingBrand: LocalizedStringResource =
    "Enter the name of the shop or club that gave you the card."
  private static let missingLabel: LocalizedStringResource =
    "Enter what the card is for, such as Member or Gift card."

  private func point(to field: Field, _ message: LocalizedStringResource) {
    focus = field
    AccessibilityNotification.Announcement(String(localized: message)).post()
  }
}

/// A text field after its name. The names share a column, so that the fields line up, and the
/// text starts at the leading edge, where a space typed at its end shows.
/// VoiceOver skips the name, so a field with a prompt needs an accessibility label of its own.
private struct FieldRow<Field: View>: View {
  private let title: LocalizedStringKey
  private let field: Field
  @ScaledMetric private var titleWidth = 84

  init(_ title: LocalizedStringKey, @ViewBuilder field: () -> Field) {
    self.title = title
    self.field = field()
  }

  var body: some View {
    HStack {
      Text(title)
        .frame(width: titleWidth, alignment: .leading)
        .accessibilityHidden(true)
      field
    }
  }
}

private struct FormatPicker: View {
  @Binding var selection: BarcodeFormat
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    List(BarcodeFormat.allCases, id: \.self) { format in
      Button {
        selection = format
        dismiss()
      } label: {
        VStack(spacing: 10) {
          HStack {
            Text(format.title).font(.headline)
            Spacer()
            if format == selection {
              Image(systemName: "checkmark")
                .foregroundStyle(Color.brand)
                .bold()
                .accessibilityHidden(true)
            }
          }
          if let sample = format.sampleValue {
            BarcodeView(sample, format: format)
              .padding(8)
              .frame(maxWidth: .infinity)
              .frame(height: format.isSquare ? 136 : 96)
              .background(.white, in: .rect(cornerRadius: 16, style: .continuous))
              .accessibilityHidden(true)
          }
        }
        .padding(.vertical, 4)
      }
      .tint(.primary)
      .accessibilityAddTraits(format == selection ? .isSelected : [])
    }
    .navigationTitle("Code format")
    .navigationBarTitleDisplayMode(.inline)
  }
}

extension BarcodeFormat {
  var title: LocalizedStringResource {
    switch self {
    case .none: "No code"
    case .code128: "Code 128"
    case .ean13: "EAN-13"
    case .qrCode: "QR code"
    case .pdf417: "PDF417"
    case .aztec: "Aztec"
    case .code39: "Code 39"
    case .code93: "Code 93"
    case .ean8: "EAN-8"
    case .upcA: "UPC-A"
    case .upcE: "UPC-E"
    case .itf: "ITF"
    case .itf14: "ITF-14"
    case .codabar: "Codabar"
    case .dataMatrix: "Data Matrix"
    }
  }
}
