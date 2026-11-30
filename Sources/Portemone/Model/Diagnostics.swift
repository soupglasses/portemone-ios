// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CoreTransferable
import Foundation
import MetricKit
import OSLog
import UIKit

/// What happened, and iOS's own crash reports, for the person to share. Nothing in it says which
/// cards or stores they have, or where they were.
final class Diagnostics: NSObject, MXMetricManagerSubscriber {
  static let shared = Diagnostics()

  private static let logger = Logger(subsystem: "dev.finnes.portemone", category: "events")
  private static let folder = URL.applicationSupportDirectory.appending(path: "Diagnostics")
  private static let eventsFile = folder.appending(path: "events.txt")
  private static let maximumEvents = 500
  private static let maximumReports = 5

  func start() {
    MXMetricManager.shared.add(self)
  }

  static func record(_ event: String) {
    logger.notice("\(event, privacy: .public)")
    let lines = (events() + ["\(Date.now.ISO8601Format()) \(event)"]).suffix(maximumEvents)
    write(Data(lines.joined(separator: "\n").utf8), to: eventsFile)
  }

  nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
    let reports = payloads.map { (date: $0.timeStampEnd, data: $0.jsonRepresentation()) }
    Task { @MainActor in
      for report in reports {
        let name = "report-\(report.date.ISO8601Format(.iso8601(timeZone: .gmt)))-\(UUID()).json"
        Self.write(report.data, to: Self.folder.appending(path: name))
      }
      for old in Self.reports().dropLast(Self.maximumReports) {
        try? FileManager.default.removeItem(at: old)
      }
    }
  }

  nonisolated func didReceive(_ payloads: [MXMetricPayload]) {}

  /// The version and its build, as TestFlight names them.
  static var version: String {
    let info = Bundle.main.infoDictionary
    return "\(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))"
  }

  static func export(state: [String]) throws -> URL {
    var parts = [
      "Portemoné \(version)",
      "iOS \(UIDevice.current.systemVersion)",
    ]
    parts += state + ["", "Events"] + events()
    for report in reports() {
      parts += [
        "", report.lastPathComponent, (try? String(contentsOf: report, encoding: .utf8)) ?? "",
      ]
    }
    let file = URL.temporaryDirectory.appending(path: "Portemone diagnostics.txt")
    try Data(parts.joined(separator: "\n").utf8).write(to: file)
    return file
  }

  private static func events() -> [String] {
    (try? String(contentsOf: eventsFile, encoding: .utf8))?
      .split(separator: "\n").map(String.init) ?? []
  }

  private static func reports() -> [URL] {
    let files =
      (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
      ?? []
    return files.filter { $0.pathExtension == "json" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  private static func write(_ data: Data, to file: URL) {
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    // Arrivals are handled while the phone is locked.
    try? data.write(
      to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }
}

/// Collected when the person shares it.
struct DiagnosticsFile: Transferable {
  let state: [String]

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(exportedContentType: .plainText) { file in
      SentTransferredFile(try await Diagnostics.export(state: file.state))
    }
  }
}
