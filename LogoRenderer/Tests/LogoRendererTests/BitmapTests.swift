// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import LogoRenderer
import Testing

struct BitmapTests {
  private let clear: [UInt8] = [0, 0, 0, 0]
  private let red: [UInt8] = [200, 16, 46, 255]

  @Test func `trims the empty margin`() {
    let pixels = [clear, clear, clear, clear, red, red, clear, clear, clear].flatMap(\.self)
    #expect(
      Bitmap(premultiplied: pixels, width: 3, height: 3).trimmed()
        == Bitmap(premultiplied: red + red, width: 2, height: 1))
  }

  @Test func `keeps an image without a margin`() {
    let bitmap = Bitmap(premultiplied: red + clear + clear + red, width: 2, height: 2)
    #expect(bitmap.trimmed() == bitmap)
  }

  @Test func `keeps an empty image`() {
    let bitmap = Bitmap(premultiplied: clear + clear, width: 2, height: 1)
    #expect(bitmap.trimmed() == bitmap)
  }
}
