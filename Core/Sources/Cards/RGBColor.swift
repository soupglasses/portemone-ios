// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import LogoRenderer

public typealias RGBColor = LogoRenderer.RGBColor

extension RGBColor {
  public static let teal = Self(hex: 0x146C64)
  public static let swatches: [Self] = [0x146C64, 0x245A81, 0x694B78, 0xA54835, 0x42474E]
    .map { Self(hex: $0) }
}
