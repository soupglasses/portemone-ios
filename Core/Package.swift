// swift-tools-version: 6.2
// SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
// SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
import PackageDescription

let package = Package(
  name: "Core",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [
    .library(name: "Barcodes", targets: ["Barcodes"]),
    .library(name: "Cards", targets: ["Cards"]),
    .library(name: "Geofencing", targets: ["Geofencing"]),
  ],
  dependencies: [.package(path: "../LogoRenderer")],
  targets: [
    .target(name: "Barcodes"),
    .target(
      name: "Cards",
      dependencies: [
        "Barcodes", "Geofencing", .product(name: "LogoRenderer", package: "LogoRenderer"),
      ]),
    .target(name: "Geofencing"),
    .testTarget(name: "BarcodesTests", dependencies: ["Barcodes"]),
    .testTarget(name: "CardsTests", dependencies: ["Cards"]),
    .testTarget(name: "GeofencingTests", dependencies: ["Geofencing"]),
  ]
)
