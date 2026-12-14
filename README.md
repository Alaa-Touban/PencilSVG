# PencilSVG

[![Tests](https://github.com/Alaa-Touban/PencilSVG/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/Alaa-Touban/PencilSVG/actions/workflows/tests.yml)

Turn Apple Pencil drawings (`PKDrawing`) into SVG that looks like what PencilKit drew.

![The same drawing rendered by PencilKit and as SVG](Examples/comparison.png)

PencilKit can export pictures, but not vectors. PencilSVG writes each stroke as a
filled shape, so changing widths, the fountain pen's slanted nib and erased parts
all survive. It has no dependencies.

## Use it in an app

Add this repository in Xcode under **File > Add Package Dependencies**, then:

```swift
import PencilKit
import PencilSVG

let svg = canvasView.drawing.svg()

let page = canvasView.drawing.svg(options: SVGOptions(
    frame: CGRect(x: 0, y: 0, width: 768, height: 1024),
    background: "white"
))
```

If you only need the shape of one stroke, `stroke.outline()` returns a `CGPath`.
Fill it with the nonzero winding rule.

Needs iOS 14, macOS 11 or visionOS 1, and Swift 5.9 or later.

## Use it from the command line

The tool runs on a Mac and reads the data from `PKDrawing.dataRepresentation()`:

```sh
swift run pencil2svg Examples/sample.drawing -o sample.svg --background white
```

## Why the widths are right

`PKStrokePoint.size` is not the width PencilKit draws. We measured it by
rendering strokes and counting pixels:

| Ink | Drawn width for a stored size `s` |
| --- | --- |
| Pen, monoline | `2s - 4`, and nothing at all at 2 or below |
| Fountain pen | a nib `2s - 4` long and a quarter as wide, turned to the pencil's azimuth |
| Reed pen | a nib about `1.75s` long and an eighth as wide, turned to the azimuth |
| Marker | a nib about `1.5s` long and a third as wide, turned to the azimuth |
| Pencil | about `1.7s` |
| Watercolor | about `1.6s` |
| Crayon | about `1.4s` |

The tests draw the same strokes with PencilKit and from the SVG, then compare
pixels. On a wavy test stroke, pen, monoline and fountain pen overlap by 98% or
more. Using the stored size as the width gives only 64% to 83% for the pen.

Apple doesn't document these numbers. They were measured on macOS 27.2, and the
tests also pass on macOS 15 and 26, but another release could change them. If the tests fail on your system, please open an issue.

## Limits

- Pencil, crayon, watercolor, marker and reed pen become flat shapes. Their grain
  and soft edges are lost, and opacity is averaged over the stroke.
- Inks added after the reed pen are drawn like the pen until someone measures them.
- The marker uses `mix-blend-mode: multiply`. Browsers support it, but some
  editors ignore it.
- Tight turns and sharp corners are made of overlapping pieces within one path.
  They fill correctly, but a laser cutter or plotter will need them merged first.
- Colours are converted to sRGB.

## Tests

```sh
swift test
```

The pixel tests need a Mac. They also run on GitHub for every push and pull
request, and once a week.

## Licence

[MIT](LICENSE)
