import SwiftUI
import UniformTypeIdentifiers

extension Artwork {
  func styledText() throws -> AttributedString {
    var result = AttributedString()
    try runs { run, color in
      try Task.checkCancellation()
      var piece = AttributedString(String(run))
      if let color {
        piece.foregroundColor = Color(
          .sRGB, red: Double(color.red) / 255,
          green: Double(color.green) / 255, blue: Double(color.blue) / 255)
      }
      result.append(piece)
    }
    return result
  }
}

@MainActor
final class Studio: ObservableObject {
  @Published var source: Source
  @Published var settings: Settings { didSet { refresh() } }
  private(set) var art: Artwork
  @Published var preview: AttributedString
  @Published var loading = false
  @Published var rendering = false
  @Published var error: String?
  @Published var hint = "Drop an image anywhere to replace the example."
  private var decoder: Task<Void, Never>?
  private var renderer: Task<Void, Never>?
  private let defaults: UserDefaults?

  init(defaults: UserDefaults? = .standard) {
    self.defaults = defaults
    let image = Source.sample
    let preferences =
      defaults?.data(forKey: "ascii.settings")
      .flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
    source = image
    settings = preferences
    let initial = (try? preferences.convert(image)) ?? .empty
    art = initial
    preview = (try? initial.styledText()) ?? AttributedString()
  }

  var busy: Bool { loading || rendering }

  func choose() {
    let picker = NSOpenPanel()
    picker.allowedContentTypes = Source.formats
    picker.message = "Open an image to generate text art"
    if picker.runModal() == .OK, let url = picker.url { load(url) }
  }

  func load(_ url: URL) {
    decoder?.cancel()
    loading = true
    error = nil
    decoder = Task {
      let worker = Task.detached(priority: .userInitiated) { try Source.open(url) }
      let result = await worker.result
      guard !Task.isCancelled else { return }
      loading = false
      switch result {
      case .success(let image):
        source = image
        hint =
          image.frames > 1
          ? "Using the first frame of \(image.frames)." : "Original image preserved."
        refresh()
      case .failure(let issue):
        error = issue.localizedDescription
      }
    }
  }

  func cancel() {
    decoder?.cancel()
    loading = false
    renderer?.cancel()
    rendering = false
    hint = "Cancelled. Adjust a setting to refresh."
  }

  func refresh() {
    renderer?.cancel()
    rendering = true
    error = nil
    art = .empty
    preview = AttributedString()
    let original = source
    let options = settings
    renderer = Task {
      do {
        try await Task.sleep(for: .milliseconds(90))
        let worker = Task.detached(priority: .userInitiated) {
          let result = try options.convert(original)
          return (result, try result.styledText())
        }
        let (result, styled) = try await withTaskCancellationHandler(
          operation: { try await worker.value }, onCancel: { worker.cancel() })
        try Task.checkCancellation()
        art = result
        preview = styled
        if let data = try? JSONEncoder().encode(options) {
          defaults?.set(data, forKey: "ascii.settings")
        }
      } catch {
        if Task.isCancelled { return }
        self.error = error.localizedDescription
      }
      rendering = false
    }
  }

  func copy() {
    NSPasteboard.general.clearContents()
    let item = NSPasteboardItem()
    item.setString(art.text, forType: .string)
    if !art.colors.isEmpty {
      item.setString(Format.html.encode(art, fenced: false), forType: .html)
    }
    if NSPasteboard.general.writeObjects([item]) {
      hint = "Copied artwork to the clipboard."
    } else {
      error = "Could not write to the clipboard."
    }
  }

  func export(_ format: Format, fenced: Bool) {
    let panel = NSSavePanel()
    let stem = source.url?.deletingPathExtension().lastPathComponent ?? "sunset"
    panel.nameFieldStringValue = stem + "-ascii." + format.ext
    panel.allowedContentTypes = [UTType(filenameExtension: format.ext) ?? .plainText]
    guard panel.runModal() == .OK, let target = panel.url else { return }
    do {
      try source.save(format.encode(art, fenced: fenced), to: target)
      hint = "Saved \(target.lastPathComponent)."
    } catch { self.error = error.localizedDescription }
  }
}

private enum Ink {
  static let canvas = Color(red: 0.058, green: 0.065, blue: 0.10)
  static let panel = Color(red: 0.095, green: 0.105, blue: 0.16)
  static let accent = Color(red: 0.52, green: 0.33, blue: 0.97)
  static let ice = Color(red: 0.56, green: 0.90, blue: 0.96)
  static let subtle = Color(white: 0.76)
  static let line = Color.white.opacity(0.13)
}

struct StudioView: View {
  @ObservedObject var studio: Studio
  @State private var format = Format.html
  @State private var fenced = true
  @State private var textOnly = false
  @State private var zoom = 0.0
  @State private var dropping = false

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 14) {
        Image(systemName: "character.textbox").font(.title).foregroundStyle(Ink.ice)
        Text("ASCII Studio").font(.system(size: 22, weight: .bold, design: .rounded))
        Spacer()
        Button("Open image", systemImage: "photo.badge.plus", action: studio.choose)
          .keyboardShortcut("o")
        Button("Copy", systemImage: "doc.on.doc", action: studio.copy)
          .keyboardShortcut("c", modifiers: [.command, .shift])
          .disabled(studio.busy || studio.art.text.isEmpty)
        Button("Export", systemImage: "square.and.arrow.up") {
          studio.export(format, fenced: fenced)
        }
        .buttonStyle(.borderedProminent).tint(Ink.accent)
        .keyboardShortcut("s").disabled(studio.busy || studio.art.text.isEmpty)
      }
      .controlSize(.large).padding(.horizontal, 22).frame(height: 74).background(Ink.panel)
      Divider()
      HStack(spacing: 0) {
        ScrollView {
          VStack(alignment: .leading, spacing: 16) {
            HStack {
              Text("Adjustments").font(.headline)
              Spacer()
              Button("Reset") {
                studio.settings = Settings()
                format = .html
              }
              .keyboardShortcut("r").buttonStyle(.link).foregroundStyle(Ink.ice)
            }
            slider("Columns", $studio.settings.width, 16...240, 1, 0)
            slider("Cell ratio", $studio.settings.correction, 0.25...1, 0.01, 2)
            Divider()
            Picker("Ramp", selection: $studio.settings.ramp) {
              ForEach(Ramp.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if studio.settings.ramp == .custom {
              TextField("Dark to bright", text: $studio.settings.custom).font(.body.monospaced())
            } else {
              Text(studio.settings.ramp.glyphs).font(.system(.body, design: .monospaced))
                .foregroundStyle(Ink.ice).lineLimit(1).minimumScaleFactor(0.72)
                .frame(maxWidth: .infinity, minHeight: 34).background(
                  Ink.canvas, in: RoundedRectangle(cornerRadius: 7))
            }
            slider("Brightness", $studio.settings.brightness, -0.5...0.5, 0.01, 2)
            slider("Contrast", $studio.settings.contrast, 0...3, 0.01, 2)
            Toggle("Source colors", isOn: $studio.settings.color)
              .help("Match each character to its image color. Export as HTML to keep colors.")
            Toggle("Invert values", isOn: $studio.settings.invert)
            Toggle("White under transparency", isOn: $studio.settings.white)
            Divider()
            Picker("Export", selection: $format) {
              ForEach(Format.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            if format == .markdown { Toggle("Fenced code block", isOn: $fenced) }
          }.padding(20)
        }.frame(width: 254).background(Ink.panel)
        Divider()
        VStack(alignment: .leading, spacing: 18) {
          HStack {
            VStack(alignment: .leading, spacing: 5) {
              Text(studio.source.url?.lastPathComponent ?? "Sunset · Example")
                .font(.title2.weight(.semibold)).lineLimit(1).truncationMode(.middle)
              Text("\(studio.source.width) × \(studio.source.height) pixels")
                .foregroundStyle(Ink.subtle).font(.callout.monospacedDigit())
            }
            Spacer()
            Picker("Layout", selection: $textOnly) {
              Text("Compare").tag(false)
              Text("Text only").tag(true)
            }.labelsHidden().pickerStyle(.segmented).frame(width: 186)
          }
          HStack(spacing: 14) {
            if !textOnly {
              panel("SOURCE", system: "photo") {
                Image(decorative: studio.source.image, scale: 1.0)
                  .resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 6)).padding(
                    12)
              }
            }
            panel("ASCII", system: "text.alignleft") { artwork }
          }
          HStack(spacing: 10) {
            if let size = try? studio.settings.dimensions(for: studio.source) {
              Text("\(size.0) columns × \(size.1) rows")
                .foregroundStyle(Ink.ice).monospacedDigit()
            }
            Spacer()
            Picker("Preview size", selection: $zoom) {
              Text("Fit").tag(0.0)
              ForEach([8, 10, 12, 16, 20], id: \.self) { Text("\($0) pt").tag(Double($0)) }
            }.frame(width: 168)
          }
          Text("Small details fade at narrow widths. Adjust the cell ratio to suit your font.")
            .font(.callout).foregroundStyle(Ink.subtle)
        }.padding(22)
      }
      Divider()
      HStack(spacing: 8) {
        if studio.busy {
          ProgressView().controlSize(.small)
          Text(studio.loading ? "Reading image…" : "Rendering text…")
          Button("Cancel", action: studio.cancel)
        } else if let problem = studio.error {
          Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        } else {
          Label(studio.hint, systemImage: "info.circle").foregroundStyle(Ink.subtle)
        }
        Spacer()
      }.padding(.horizontal, 20).frame(minHeight: 38)
    }
    .background(Ink.canvas).foregroundStyle(.white).tint(Ink.accent)
    .environment(\.colorScheme, .dark)
    .frame(minWidth: 910, minHeight: 710)
    .overlay {
      if dropping {
        RoundedRectangle(cornerRadius: 12).stroke(Ink.ice, lineWidth: 3).allowsHitTesting(false)
      }
    }
    .dropDestination(for: URL.self) { urls, _ in
      guard let url = urls.first, url.isFileURL else { return false }
      studio.load(url)
      return true
    } isTargeted: {
      dropping = $0
    }
  }

  private func slider(
    _ label: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ step: Double,
    _ digits: Int
  ) -> some View {
    VStack(spacing: 5) {
      HStack {
        Text(label)
        Spacer()
        Text(
          value.wrappedValue.formatted(
            .number.precision(.fractionLength(digits)).locale(Locale(identifier: "en_US")))
        )
        .monospacedDigit().foregroundStyle(Ink.ice)
      }
      Slider(value: value, in: range, step: step).accessibilityLabel(label)
    }
  }

  private func panel<V: View>(_ title: String, system: String, @ViewBuilder content: () -> V)
    -> some View
  {
    VStack(alignment: .leading, spacing: 0) {
      Label(title, systemImage: system).font(.caption.bold()).tracking(1.6)
        .foregroundStyle(Ink.subtle).padding(.horizontal, 16).frame(height: 40)
      Divider()
      content().frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .background(Color.black.opacity(0.25))
    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Ink.line))
    .clipShape(RoundedRectangle(cornerRadius: 12))
  }

  private var artwork: some View {
    GeometryReader { geo in
      let rows = (try? studio.settings.dimensions(for: studio.source).1) ?? 1
      let fit = min(
        (geo.size.width - 24) / (studio.settings.width * 0.62),
        (geo.size.height - 24) / (CGFloat(rows) * 1.25))
      ScrollView([.horizontal, .vertical]) {
        Text(studio.preview)
          .font(.system(size: zoom > 0 ? zoom : max(2, fit), design: .monospaced))
          .foregroundStyle(Ink.ice).fixedSize().textSelection(.enabled)
          .padding(10).frame(minWidth: geo.size.width, minHeight: geo.size.height)
          .accessibilityLabel("Generated text artwork")
      }
    }
  }
}

#if !TESTING
  @main
  struct AsciiApp: App {
    @StateObject private var model = Studio()
    var body: some Scene {
      Window("ASCII Art Generator", id: "studio") {
        StudioView(studio: model).preferredColorScheme(.dark).environment(
          \.locale, Locale(identifier: "en_US"))
      }.defaultSize(width: 1150, height: 760)
    }
  }
#endif
