// swift-tools-version: 6.2
// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import PackageDescription

let core: [Target.Dependency] = ["Barcodes", "Cards", "Geofencing"].map {
  .product(name: $0, package: "Core")
}
let mainActor: [SwiftSetting] = [.defaultIsolation(MainActor.self)]

let package = Package(
  name: "Portemone",
  platforms: [.iOS(.v26)],
  products: [
    .library(name: "Portemone", targets: ["Portemone"]),
    .library(name: "PortemoneWidget", targets: ["PortemoneWidget"]),
  ],
  dependencies: [.package(path: "Core"), .package(path: "LogoRenderer")],
  targets: [
    .target(
      name: "CardKit",
      dependencies: core + [.product(name: "LogoRenderer", package: "LogoRenderer")]),
    .target(
      name: "Portemone", dependencies: ["CardKit"] + core,
      resources: [.process("Resources")], swiftSettings: mainActor),
    .target(
      name: "PortemoneWidget", dependencies: ["CardKit"] + core,
      swiftSettings: mainActor,
      linkerSettings: [
        // xtool enters through NSExtensionMain; retain the Swift widget entry point.
        .unsafeFlags(["-Xlinker", "-u", "-Xlinker", "_main"])
      ]),
  ]
)
