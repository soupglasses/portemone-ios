<!--
SPDX-FileCopyrightText: 2026 Sofie Finnes <sofie+git@finnes.dev>
SPDX-License-Identifier: LicenseRef-All-Rights-Reserved
-->

# LogoRenderer

LogoRenderer finds the colors of a logo, suggests backgrounds for it, and draws it so that it can be
recognized on any background. It is written in Swift without dependencies, and works on bitmaps in
memory. On Apple platforms a `Bitmap` converts from and to a `CGImage`.

## Use

Add the directory as a package dependency, then:

```swift
import LogoRenderer

guard let bitmap = Bitmap(cgImage) else { return }
let logo = Logo(bitmap)

logo.colors                       // the logo's own colors, the best background first
logo.shades()                     // darker and lighter backgrounds
logo.plate                        // the color of the sign it is printed on, if any
logo.isRedrawn(on: .black)        // whether it has to change on black
logo.image(on: .black).trimmed()  // how it looks there, without an empty margin
```

Keep the original image and draw from it for each background. `Logo` never changes it, and a drawn
image is only meant for the background that it was drawn for. `image(on:)` has the size of the
original, and `trimmed()` removes the margin that a plate leaves when it disappears.

When a logo is only shown small, pass a reduced version too: `Logo(bitmap, drawnFrom: small)`. The
colors still come from the full image, where they are not blended by scaling.

`Logo` is `Sendable`. Creating it reads every pixel several times, so do it off the main thread.

## Terms

- An **ink** is one of the logo's own colors.
- A **shape** is a connected area of one ink.
- An **outline** is a shape that meets the surroundings of the logo.
- A **mark** is a shape inside another, and a **counter** is the inside of a mark, as in an O.
- A **plate** is a rectangle, possibly with rounded corners, that surrounds everything else.

## Rules

### Colors

1. Colors are values of pixels in the logo, never averages or the blends along edges.
2. Flat colors are offered exactly. Gradients and photos are reduced to the pixels that represent
   them best.
3. A logo on a plate suggests the color of its plate first. Others suggest the most colorful and
   common color first, and a color that nearly hides the logo last.

### Shades

1. Shades are darker and lighter versions of the logo's two main hues, or of gray when it has none.
2. A shade is only offered where the outline has a clear contrast. A logo is therefore never redrawn
   on one of its shades.
3. Black and white are not shades. An app offers them by itself.

### Drawing

1. The logo stays as it is unless its outline is lost on the background. Colors that are only
   related do not count: they have to be nearly the same. On black, gray and white, where dark and
   pale colors are hard to tell apart, the outline needs some contrast.
2. A plate that is lost disappears, so that the logo sits directly on the background. On the exact
   color of its plate, nothing else changes.
3. Any other outline that is lost turns black or white, whichever is readable there. A logo of one
   color therefore looks like text on that color.
4. A mark that is hard to read on a shape that turned black or white becomes transparent, and the
   counters in it follow the shape around it.
5. Elsewhere, a shape in the color of the background becomes transparent, like the holes in a logo.
6. Marks otherwise keep their color, also when it is close to the background.
7. Blended pixels along edges keep the same mix, of the new colors. Soft edges keep their
   transparency, so no fringe of an old color remains.
8. A rectangle of a single ink is a picture whose details are too small to be inks. It stays as it
   is.

The thresholds are constants at the top of `LogoDrawing` and `LogoPalette`. Distances are in
[Oklab](https://bottosson.github.io/posts/oklab/), and contrast is the
[contrast ratio of WCAG](https://www.w3.org/TR/WCAG22/#dfn-contrast-ratio).

## Test

```sh
swift test
```

The tests draw small logos as text and only use the public interface, so each shows one rule.
Portemoné's `DemoLogoTests` apply the rules to whole logos.
