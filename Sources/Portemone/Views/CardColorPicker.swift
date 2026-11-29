// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CardKit
import Cards
import SwiftUI

/// Every choice is a small card, with the logo as it looks on that color.
struct CardColorPicker: View {
  let hasLogo: Bool
  let artwork: LogoArtwork?
  /// The logo as drawn on the custom color.
  let customLogo: Data?
  @Binding var selection: RGBColor
  /// The last custom color, which stays on offer while another one is selected.
  @Binding var custom: RGBColor?
  @Binding var isChoosingCustom: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      if hasLogo, artwork == nil {
        Color.clear.frame(height: 246)
      } else {
        if !colors.isEmpty { group("From the logo", colors) }
        if !shades.isEmpty { group("Shades", shades) }
        group("Colors", basics, hasCustom: true)
      }
    }
    .padding(.vertical, 8)
    .sensoryFeedback(.selection, trigger: selection)
  }

  private let simple: [RGBColor] = [.black, .white]
  private var basics: [RGBColor] { (artwork == nil ? RGBColor.swatches : []) + simple }
  private var colors: [RGBColor] {
    artwork?.colors.filter { !simple.contains($0) } ?? []
  }
  private var shades: [RGBColor] { artwork?.shades ?? [] }

  private func group(
    _ title: LocalizedStringKey, _ colors: [RGBColor], hasCustom: Bool = false
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
        .accessibilityAddTraits(.isHeader)
      LazyVGrid(
        columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8
      ) {
        ForEach(colors, id: \.self) { choice($0) }
        if hasCustom { customChoice }
      }
    }
  }

  private func choice(_ color: RGBColor) -> some View {
    let isSelected = color == selection
    return Button {
      withAnimation(.smooth(duration: 0.25)) { selection = color }
    } label: {
      Tile(isSelected: isSelected) {
        Color(color).overlay { LogoView(data: artwork?.choices[color], size: 26) }
      }
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Card color \(String(format: "%06X", color.hex))")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  private var customChoice: some View {
    let offered = colors + shades + basics
    let isOffered = offered.contains(selection)
    let wheel = AngularGradient(
      colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center)
    return Button {
      if isOffered, let custom {
        withAnimation(.smooth(duration: 0.25)) { selection = custom }
      } else {
        isChoosingCustom = true
      }
    } label: {
      Tile(isSelected: !isOffered) {
        if let custom {
          Color(custom)
            .overlay { LogoView(data: customLogo, size: 26) }
            .overlay {
              RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(wheel, lineWidth: 3)
            }
        } else {
          Color(.tertiarySystemFill).overlay {
            Circle().strokeBorder(wheel, lineWidth: 4).frame(width: 26, height: 26)
          }
        }
      }
    }
    .onChange(of: selection, initial: true) {
      if !offered.contains(selection) { custom = selection }
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Custom color")
    .accessibilityAddTraits(isOffered ? [] : .isSelected)
    .background { ColorSheet(isPresented: $isChoosingCustom, selection: $selection) }
  }
}

/// Presents the system's color picker, which has to present itself again after its eyedropper and
/// so cannot be a part of a SwiftUI sheet.
private struct ColorSheet: UIViewControllerRepresentable {
  @Binding var isPresented: Bool
  @Binding var selection: RGBColor

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

  func updateUIViewController(_ controller: UIViewController, context: Context) {
    let coordinator = context.coordinator
    coordinator.sheet = self
    if isPresented, coordinator.picker == nil {
      let picker = UIColorPickerViewController()
      picker.supportsAlpha = false
      picker.selectedColor = UIColor(Color(selection))
      picker.delegate = coordinator
      picker.sheetPresentationController?.delegate = coordinator
      // Low enough to leave the card in view.
      let detent = UISheetPresentationController.Detent.custom { $0.maximumDetentValue * 0.6 }
      picker.sheetPresentationController?.detents = [detent]
      picker.sheetPresentationController?.largestUndimmedDetentIdentifier = detent.identifier
      coordinator.picker = picker
      controller.present(picker, animated: true)
    } else if !isPresented, let picker = coordinator.picker {
      coordinator.picker = nil
      picker.dismiss(animated: true)
    }
  }

  static func dismantleUIViewController(_ controller: UIViewController, coordinator: Coordinator) {
    coordinator.picker?.dismiss(animated: true)
  }

  final class Coordinator: NSObject, UIColorPickerViewControllerDelegate,
    UISheetPresentationControllerDelegate
  {
    var sheet: ColorSheet
    var picker: UIColorPickerViewController?

    init(_ sheet: ColorSheet) { self.sheet = sheet }

    func colorPickerViewController(
      _ controller: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool
    ) {
      let resolved = Color(color).resolve(in: EnvironmentValues())
      func channel(_ value: Float) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
      sheet.selection = RGBColor(
        red: channel(resolved.red), green: channel(resolved.green), blue: channel(resolved.blue))
    }

    func colorPickerViewControllerDidFinish(_ controller: UIColorPickerViewController) { close() }

    /// A swipe down does not count as finishing.
    func presentationControllerDidDismiss(_ controller: UIPresentationController) { close() }

    private func close() {
      picker = nil
      sheet.isPresented = false
    }
  }
}

private struct Tile<Content: View>: View {
  let isSelected: Bool
  @ViewBuilder let content: Content

  var body: some View {
    content
      .frame(height: 46)
      .clipShape(.rect(cornerRadius: 11, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.primary.opacity(0.12))
      }
      .padding(4)
      .overlay {
        RoundedRectangle(cornerRadius: 15, style: .continuous)
          .strokeBorder(Color.brand, lineWidth: 2.5)
          .opacity(isSelected ? 1 : 0)
      }
  }
}
