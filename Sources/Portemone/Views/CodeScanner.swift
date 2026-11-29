// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import AVFoundation
import Barcodes
import SwiftUI
import VisionKit

/// Reads the code on a card with the camera, and tells which format it has.
struct CodeScanner: View {
  /// False on an iPhone without a camera that scans, and in the simulator.
  static var isSupported: Bool { DataScannerViewController.isSupported }

  let onScan: (ScannedCode) -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @State private var hasAccess: Bool?

  var body: some View {
    Group {
      switch hasAccess {
      case true?:
        DataScanner(onScan: onScan)
          .ignoresSafeArea()
          .overlay(alignment: .top) {
            Text("Point the camera at the code on your card")
              .font(.subheadline)
              .multilineTextAlignment(.center)
              .padding(.horizontal, 16)
              .padding(.vertical, 10)
              .glassEffect()
              .padding()
          }
      case false?:
        ContentUnavailableView {
          Label("The camera is turned off", systemImage: "camera")
        } description: {
          Text("To scan the code on your card, allow Portemoné to use the camera in Settings.")
        } actions: {
          if let settings = URL(string: UIApplication.openSettingsURLString) {
            Button("Open Settings") { openURL(settings) }
          }
        }
      case nil: Color.clear
      }
    }
    .safeAreaInset(edge: .bottom) {
      Button("Enter manually") { dismiss() }
        .buttonStyle(.glass)
        .controlSize(.large)
        .padding()
    }
    .task { hasAccess = await AVCaptureDevice.requestAccess(for: .video) }
  }
}

private struct DataScanner: UIViewControllerRepresentable {
  let onScan: (ScannedCode) -> Void

  func makeUIViewController(context: Context) -> DataScannerViewController {
    let scanner = DataScannerViewController(
      recognizedDataTypes: [.barcode(symbologies: ScannedCode.symbologies)],
      isHighlightingEnabled: true)
    scanner.delegate = context.coordinator
    return scanner
  }

  func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
    context.coordinator.onScan = onScan
    if !scanner.isScanning { try? scanner.startScanning() }
  }

  static func dismantleUIViewController(
    _ scanner: DataScannerViewController, coordinator: Coordinator
  ) {
    scanner.stopScanning()
  }

  func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

  final class Coordinator: DataScannerViewControllerDelegate {
    var onScan: (ScannedCode) -> Void

    init(onScan: @escaping (ScannedCode) -> Void) { self.onScan = onScan }

    func dataScanner(
      _ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
      allItems: [RecognizedItem]
    ) {
      for case .barcode(let barcode) in addedItems {
        if let code = ScannedCode(barcode.observation) {
          dataScanner.stopScanning()
          return onScan(code)
        }
      }
    }
  }
}
