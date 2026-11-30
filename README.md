<!--
SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
-->

<p align="center">
  <img src="docs/assets/portemone.svg" width="160" height="160" alt="Portemoné logo">
</p>

<h1 align="center">Portemoné for iOS</h1>

<p align="center">Your loyalty card, ready when you reach the store.</p>

An iPhone wallet for loyalty cards, with PKPass import, scannable codes, Live Activities and
nearby-card notifications. Requires iOS 26+.

<table>
  <tr>
    <td>
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshots/dark/wallet.png">
        <img src="docs/assets/screenshots/light/wallet.png" width="240" alt="Wallet with fictional membership cards, and the nearby one's code ready to scan">
      </picture>
    </td>
    <td>
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshots/dark/card.png">
        <img src="docs/assets/screenshots/light/card.png" width="240" alt="Brutto Minus card with its QR code">
      </picture>
    </td>
    <td>
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshots/dark/code-128.png">
        <img src="docs/assets/screenshots/light/code-128.png" width="240" alt="Flatpack Family card with its Code 128 barcode">
      </picture>
    </td>
    <td>
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/assets/screenshots/dark/lock-screen.png">
        <img src="docs/assets/screenshots/light/lock-screen.png" width="240" alt="Brutto Minus Live Activity with a scannable QR code">
      </picture>
    </td>
  </tr>
</table>

## Install

<a href="https://testflight.apple.com/join/BYx1m8Vw"><img src="docs/assets/testflight.svg" width="264" height="48" alt="Join the TestFlight beta"></a>

## Features

- Cards near you come first, with the nearest one's code ready to scan. The others show how far
  their nearest store is.
- Tap a card's code to turn the screen to full brightness for a scanner, and again to turn it back.
- Save the stores where you use a card. iOS watches the ones near you for arrivals and departures,
  and Portemoné updates the list as you travel.
- The right card shows up as a notification when you reach a saved store. It goes away when you
  leave.
- Show a card on the Lock Screen yourself, as a Live Activity with its code.
- Add a card by scanning its code with the camera, which also finds the code's format. Or type it
  yourself, or import an Apple Wallet pass.
- Choose how close you need to be for each store's card to appear.

## Card formats

- Linear: Code 128, Code 39, Code 93, EAN-13, EAN-8, UPC-A, UPC-E, ITF, ITF-14 and Codabar.
- 2D: QR, PDF417, Aztec and Data Matrix.
- Plain: cards without a barcode.

## Development

See [DEVELOPMENT.md](DEVELOPMENT.md) for building, testing and installing from Linux or macOS.

## Privacy and license

Portemoné stores your cards, reads the codes that you scan and matches nearby stores on your iPhone.
Maps and store searches use
Apple Maps, which receives what you search for. Notifications and Live Activities show your card's
code on the Lock Screen. To start a Live Activity while the app is closed, Portemoné asks Apple for
it through a relay. That request says that a card is wanted, and neither which card nor where.

© 2026 Sofie Finnes. [All rights reserved](LICENSES/LicenseRef-All-Rights-Reserved.txt). The parts
adapted from ZXing are under [Apache 2.0](LICENSES/Apache-2.0.txt), as their headers state, and the
app shows that license under **Settings > Open source licenses**.
