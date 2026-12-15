# ASCII Art Generator

A desktop utility that turns images into text-based artwork. It analyzes image brightness and maps pixels to characters, allowing users to create compact text illustrations for terminals, documents, code comments, and social posts.

## Product goals

- Make image-to-text conversion easy to understand and adjust.
- Keep the original image unchanged and make exports predictable.
- Produce readable output by accounting for character proportions and image aspect ratio.

## Version roadmap

### Version 0.1 — Core conversion

- Open common raster formats such as PNG, JPEG, and WebP.
- Convert the image to grayscale and map brightness to a built-in character ramp.
- Set output width and preserve the source aspect ratio, with a text-character correction factor.
- Preview the generated art and copy it to the clipboard.
- Save plain-text output as a TXT file.
- Report unsupported, corrupt, or very large images clearly.

### Version 0.2 — Controls and export

- Adjust contrast, brightness, inversion, and output width.
- Choose from built-in character ramps, including dense and sparse sets.
- Set a background treatment for transparent images.
- Export as Markdown with an optional fenced code block.
- Show estimated output dimensions and allow settings to be reset.

### Version 1.0 — Polished workflow

- Add custom character ramps and remember recent settings.
- Support drag and drop and provide side-by-side source and output previews.
- Add shortcuts for opening, copying, exporting, and resetting.
- Improve accessibility with labeled controls and scalable preview text.
- Handle large inputs with progress feedback and cancellation.

### Version 2.0 — Advanced output

- Add optional ANSI color output and HTML export with styling.
- Support batch conversion and reusable presets.
- Explore animated image frame conversion with frame-rate and frame-count limits.

## Typical workflow

Choose or drop an image, adjust width and character ramp, tune brightness and contrast, review the preview, then copy or export the result. Changing a setting should refresh the preview without reopening the image.

## Conversion notes

The result is an approximation: small details may disappear when output is narrow, and different fonts render characters at different proportions. The app should explain these limits and let users tune width and contrast rather than promise an exact reproduction.
