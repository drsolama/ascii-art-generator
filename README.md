# ASCII Art Generator

Turn a photo into colored monospaced text on macOS. Drop an image, compare it with its text rendering, then copy the result or save TXT, Markdown or a standalone HTML file. The built-in sunset is drawn locally and works without an input file.

![Sunset compared with its ASCII rendering in the desktop app](docs/preview.png)

## Run

Use macOS 14 or newer and the Xcode Command Line Tools with Swift 5.9 or newer. No packages, accounts or network connections are required.

```sh
make test
make run
```

`make app` builds an ad-hoc signed `build/AsciiArt.app` for the current Mac. Open it in Finder or use `make run`. The app is designed for local builds and has no Apple notarization. Use `make preview` in a graphical login session to regenerate the screenshot.

## Working with images

- **⌘O** opens PNG, JPEG, WebP, TIFF, GIF or BMP. Drag and drop works anywhere in the window. Animated images use the first frame.
- **Source colors** is on by default. Each character uses the sampled sRGB color of its image cell. Brightness, contrast and inversion change the glyphs while preserving their colors. Turn off Source colors for a single ink color.
- Adjust the number of columns and the width-to-height ratio of a character cell. A ratio of 0.5 works for many monospace fonts. The preview size only affects the display.
- Pick a ramp or enter 2–96 printable ASCII characters ordered from dark to bright. Invert for dark ink on paper. Transparent pixels can be composited on black or white.
- **⇧⌘C** copies plain text and, in color mode, HTML for apps that support rich paste. **⌘S** saves the selected format. HTML preserves colors by default. TXT and Markdown contain plain characters. Markdown supports optional code fences. **⌘R** resets the conversion settings.

The app retains conversion settings in user defaults. It does not keep a history of selected images. The original and its file links are protected against accidental export. Input is limited to 48 MiB and 60 megapixels. Image I/O reads an oriented thumbnail before brightness sampling. Output is capped at 240 columns and 600 rows. Cancel discards pending work, though a system image decode already in progress may finish in the background.

The [roadmap](ROADMAP.md) includes future ideas such as ANSI color and batch conversion. [MIT license](LICENSE).
