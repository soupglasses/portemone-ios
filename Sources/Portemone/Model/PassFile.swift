// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import CardKit
import Cards
import Foundation
import PassKit

nonisolated enum PassFile {
  private nonisolated struct UntrustedPass: Error {}

  @concurrent static func card(at url: URL) async throws -> Card {
    let data = try data(at: url)
    var card = try PassImport.card(from: data, languages: Locale.preferredLanguages)
    // PassKit verifies the issuer's signature.
    do { _ = try PKPass(data: data) } catch { throw UntrustedPass() }
    if let logo = card.logo { card.logo = await LogoImage.prepared(from: logo) }
    return card
  }

  private static func data(at url: URL) throws -> Data {
    let isScoped = url.startAccessingSecurityScopedResource()
    defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
    // iOS leaves the copies it makes for the app there.
    defer { if isInInbox(url) { try? FileManager.default.removeItem(at: url) } }
    var coordinationError: NSError?
    var result: Result<Data, any Error>?
    NSFileCoordinator().coordinate(readingItemAt: url, error: &coordinationError) { url in
      result = Result {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= PassImport.maximumPackageSize else { throw PassImportError.packageTooLarge }
        return try Data(contentsOf: url)
      }
    }
    guard let result else { throw coordinationError ?? CocoaError(.fileReadUnknown) }
    return try result.get()
  }

  private static func isInInbox(_ url: URL) -> Bool {
    let folder = url.standardizedFileURL.deletingLastPathComponent().resolvingSymlinksInPath()
    let inbox = URL.documentsDirectory.appending(path: "Inbox").resolvingSymlinksInPath()
    return folder.pathComponents == inbox.pathComponents
  }

  static func message(for error: any Error) -> LocalizedStringResource {
    switch error {
    case is UntrustedPass: "The pass was changed, or its signature is not valid."
    case PassImportError.unsupportedBarcodeFormat, PassImportError.unsupportedBarcodeEncoding:
      "The pass uses a code Portemoné cannot show."
    case PassImportError.invalidBarcodeMessage, PassImportError.invalidCard(.invalidCode):
      "The code in this pass does not follow its own format, so a scanner could not read it. Ask the issuer for a new pass, or add the card yourself."
    case PassImportError.packageTooLarge, PassImportError.expandsTooLarge,
      PassImportError.tooManyFiles:
      "The pass is too large."
    default: "Could not read this pass. Check the file and try again."
    }
  }
}
