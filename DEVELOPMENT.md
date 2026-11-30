<!--
SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
-->

# Development

Portemoné is developed on Linux with [xtool](https://xtool.sh), or on a Mac with Xcode. The packages
are built and tested on both. The app builds on both, and its UI tests need a Mac.

[mise](https://mise.jdx.dev) installs the linters on both, Swift and xtool on Linux, and XcodeGen on a
Mac. A Mac uses the Swift of Xcode, and xtool there is optional and installed separately.
`mise tasks` lists the tasks. The commands below
expect mise to be [activated](https://mise.jdx.dev/getting-started.html#activate-mise) in your shell.
Otherwise, put `mise exec --` before them.

## Layout

- `Core` is a Swift package without UI: codes, cards and geofencing.
- [`LogoRenderer`](LogoRenderer/README.md) is a Swift package of its own that finds the colors of a
  logo and draws it on any background.
- `Sources/CardKit` draws cards and codes for both the app and the widget.
- `Sources/Portemone` is the app, and `Sources/PortemoneWidget` its Live Activity.
- `relay` is a Cloudflare Worker that passes the app's Live Activity pushes on to Apple.
- `Tests` holds the UI tests.
- `Package.swift` and `xtool.yml` describe the app to xtool, and `project.yml` describes it to Xcode.
  Change both when you add a target or a dependency.

### Logos

The logos are fictional. `rsvg-convert -w 512 -h 512` renders those in `Support/logos`. Put real
logos to try in `Support/logos/local`, which Git ignores, and never commit one.

## Linux

### Set up

On Arch Linux, install the USB tools, the barcode scanner that the tests use and the libraries that
Swift needs, then the tools:

```sh
sudo pacman -S --needed usbmuxd libimobiledevice zxing-cpp ncurses libxml2-legacy
MISE_TASK_RUN_AUTO_INSTALL=false mise run setup-arch
mise install
```

Follow the [xtool installation instructions](https://xtool.sh/documentation/xtool/installation-linux/)
to download Xcode's archive from Apple, then run `xtool setup`, which asks for an Apple
account and extracts the SDK. `swift sdk list` then includes `darwin`.

### Prepare an iPhone

The iPhone needs iOS 26 or later. Connect one iPhone, unlock it and accept **Trust This Computer**.
If iOS asks for it, enable **Settings > Privacy & Security > Developer Mode** and trust the signing
identity under **Settings > General > VPN & Device Management**. If `idevice_id -l` finds no phone,
check `systemctl status usbmuxd`. If pairing fails, unlock the phone and run `idevicepair pair`.

## macOS

### Set up

Install Xcode 27 with an iOS simulator, then the barcode scanner that the tests use and the tools:

```sh
brew install zxing-cpp
mise install
```

### Open in Xcode

[XcodeGen](https://github.com/yonaskolb/XcodeGen) creates the project from `project.yml`. Run it again
when `project.yml` changes or files are added.

```sh
mise run project
open Portemone.xcodeproj
```

### Run the UI tests

```sh
mise run test-app
```

They launch a debug build with a temporary wallet: `--demo` shows fictional cards with two of them
nearby, `--demo-travel` watches the real location instead, and `--demo-empty` has no cards. The
result bundle is in `build`.

### Update the README's screenshots

Take them again after a visible change, and commit those in `docs/assets/screenshots`:

```sh
mise run update-screenshots
```

Without a Mac, run the Screenshots workflow on GitHub and download what it saves.

## Build and install

```sh
mise run build
mise run install
```

They use xtool and the connected iPhone on Linux, and Xcode and the simulator on a Mac.

## Relay

iOS only lets an app start a Live Activity while it is open. When a store is reached with the app
closed, the app asks the relay to have Apple start it with a push. The relay signs the request with
the APNs key, and refuses any push but one that starts an empty Live Activity. Its log says how
each push went, and nothing about the iPhone that asked. Without a relay, the app only shows the
notification.

Pushes need the Apple Developer Program. Create an APNs key under **Certificates, Identifiers &
Profiles > Keys**, and enter its key ID and your team ID as `APNS_KEY_ID` and `APNS_TEAM_ID` in
`relay/wrangler.jsonc`. Then store the key and deploy:

```sh
cd relay
wrangler secret put APNS_KEY < AuthKey.p8
wrangler deploy
```

Enter the address that `wrangler deploy` prints as `RelayURL` in `Support/App-Info.plist`.

`wrangler dev` cannot reach Apple, which only answers HTTP/2. A deployed Worker can.

## TestFlight

Pushing a tag that is a version, such as `0.1.1`, uploads that version to TestFlight and publishes
it as a release on GitHub. It then submits the build for beta review, and Apple offers it to the
external testers once it is approved. The tag's message opens the release's notes and is what
TestFlight shows the testers under "What to Test", so write it for them:

```sh
mise run release
```

It takes the next version from the commits since the last tag, where a `feat` starts a new minor
version, and opens your editor for the message.

This needs the following once:

- Register the app group `group.dev.finnes.portemone` and the identifiers `dev.finnes.portemone`
  and `dev.finnes.portemone.widget` under **Certificates, Identifiers & Profiles**. Both identifiers
  have the group, and the app's has Push Notifications.
- Create the app in App Store Connect with the identifier `dev.finnes.portemone`.
- Create an App Store Connect API key with the Admin role under **Users and Access >
  Integrations**, which Xcode needs to create the certificate that it signs with.
- Save the key, its key ID, its issuer ID and your team ID as the repository secrets and the
  variable that the TestFlight workflow reads.
- Create a group under **TestFlight > External Testing** in App Store Connect, fill in **Test
  Information**, and save the group's name as the repository variable `TESTFLIGHT_GROUP`.

An upload from a Mac needs a `BUILD_NUMBER` that is higher than the last upload's.

## Checks

[hk](https://hk.jdx.dev) runs the checks before a commit and before a push. Set it up once:

```sh
hk install --mise
```

To run the same by hand:

```sh
hk check --all
hk fix --all
hk run pre-push --all
```

The tests read every code back with `ZXingReader` of
[zxing-cpp](https://github.com/zxing-cpp/zxing-cpp), version 2.3 or later, which Debian and Ubuntu
package as `zxing-cpp-tools`. On a Mac, they also read every format back with Vision, which the app
scans cards with. `mise run test-packages` runs only the tests.

Every file needs a copyright and license header, or an entry in `REUSE.toml`.
