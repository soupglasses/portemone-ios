// swift-tools-version: 6.2
// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import PackageDescription

let package = Package(
  name: "LogoRenderer",
  platforms: [.iOS(.v17)],
  products: [.library(name: "LogoRenderer", targets: ["LogoRenderer"])],
  targets: [
    .target(name: "LogoRenderer"),
    .testTarget(name: "LogoRendererTests", dependencies: ["LogoRenderer"]),
  ]
)
