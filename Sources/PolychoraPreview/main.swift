import AppKit
import ImageIO
import UniformTypeIdentifiers
import PolychoraRender
import PolytopeKit

// Development harness: windowed preview with shader hot-reload, or a headless snapshot.
//
//   PolychoraPreview
//   PolychoraPreview --snapshot out.png [--time rotationSeconds] [--timeline seconds] [--highlight seconds]
//                    [--stereo 0…1] [--approach 0…1] [--yaw degrees] [--focus 0…1] [--fade 0…1]
//                    [--surfaces faces|cells|none] [--frame signature] [--disco] [--overlay quadrants|compact]
//   PolychoraPreview --bench [--frames 240] [--samples 4]
//   Both: [--kind 120] [--size WxH] [--theme Ink] [--detail 0|1|2] [--intensity x] [--opacity x]
//         [--cell-material acrylic|resin] [--exp insetCells] [--inset K (enables insetCells)]

let shaderURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appendingPathComponent("Shaders/Polychora.metal")
let loadShader = { try String(contentsOf: shaderURL, encoding: .utf8) }

let kindNames: [String: PolytopeKind] = ["5": .cell5, "8": .cell8, "16": .cell16, "24": .cell24, "120": .cell120, "600": .cell600]

func usageError(_ message: String) -> Never {
    FileHandle.standardError.write(Data("PolychoraPreview: \(message)\n".utf8))
    exit(64)
}

func argument(_ name: String) -> String? {
    let a = CommandLine.arguments
    guard let i = a.firstIndex(of: name) else { return nil }
    guard i + 1 < a.count, !a[i + 1].hasPrefix("--") else { usageError("\(name) requires a value") }
    return a[i + 1]
}

func number(_ name: String, in range: ClosedRange<Double>? = nil) -> Double? {
    guard let raw = argument(name) else { return nil }
    guard let value = Double(raw), value.isFinite else { usageError("\(name) expects a finite number") }
    if let range, !range.contains(value) { usageError("\(name) expects \(range.lowerBound)…\(range.upperBound)") }
    return value
}

func selectedKind() -> PolytopeKind? {
    guard let name = argument("--kind") else { return nil }
    guard let kind = kindNames[name] else { usageError("unknown --kind \(name); expected 5|8|16|24|120|600") }
    return kind
}

func dimensions(_ fallback: String) -> (Int, Int) {
    let parts = (argument("--size") ?? fallback).split(separator: "x", omittingEmptySubsequences: false)
    guard parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]),
          (1...16384).contains(w), (1...16384).contains(h) else {
        usageError("--size expects WIDTHxHEIGHT, each dimension 1…16384")
    }
    return (w, h)
}

func makeRenderer(samples: Int = 4) throws -> Renderer {
    let name = argument("--theme") ?? Theme.ink.name
    guard let theme = Theme.all.first(where: { $0.name == name }) else {
        usageError("unknown --theme \(name); expected \(Theme.all.map(\.name).joined(separator: "|"))")
    }
    let material: PolychoraSettings.CellMaterial
    switch argument("--cell-material") ?? "acrylic" {
    case "acrylic": material = .acrylic
    case "resin": material = .resin
    default: usageError("--cell-material expects acrylic|resin")
    }
    guard let d = Int(argument("--detail") ?? "1"), let detail = PolychoraSettings.Detail(rawValue: d) else {
        usageError("--detail expects 0|1|2")
    }
    let legacyInset = argument("--exp")
    if let legacyInset, legacyInset != "insetCells" { usageError("--exp expects insetCells") }
    let inset = number("--inset") ?? (legacyInset == nil ? 1 : Double(PolychoraSettings.insetScale))
    guard inset > 0, inset <= 1 else { usageError("--inset expects a scale in (0, 1]") }
    guard let device = MTLCreateSystemDefaultDevice() else { usageError("Metal is unavailable") }
    let renderer = try Renderer(device: device, sampleCount: samples, shaderSource: loadShader)
    renderer.theme = theme
    renderer.cellMaterial = material
    renderer.detail = detail
    renderer.cellInset = Float(inset)
    renderer.surfaceAdjust = .init(intensity: number("--intensity", in: 0...4) ?? 1,
                                   opacity: number("--opacity", in: 0...4) ?? 1)
    return renderer
}

// GPU time per frame by mode, at a drawable size (default: the built-in display) with 4× MSAA.
if CommandLine.arguments.contains("--bench") {
    let (width, height) = dimensions("3456x2234")
    let kinds = selectedKind().map { [$0] } ?? [.cell120, .cell600]
    let warmup = 10
    guard let frames = Int(argument("--frames") ?? "240"), frames > warmup else {
        usageError("--frames must exceed \(warmup) warm-up frames")
    }
    guard let samples = Int(argument("--samples") ?? "4"), PolychoraSettings.msaaSteps.contains(samples) else {
        usageError("--samples expects 1|2|4")
    }
    let renderer = try makeRenderer(samples: samples)
    print("Cells: \(renderer.cellMaterial.label), scale \(renderer.cellInset), \(renderer.theme.name)")
    print("kind  proj    surfaces  median ms  p90 ms")
    for kind in kinds {
        for stereo in [0.0, 1.0] {
            for surfaces in PolychoraSettings.Surfaces.allCases {
                var settings = PolychoraSettings()
                settings.polytope = kind
                renderer.surfaces = surfaces
                let show = Slideshow(settings: settings, randomStart: false)
                show.seek(timeline: 10, rotation: 0, highlight: 0)
                show.overrideStereo(stereo)
                let t = renderer.gpuTimes(show, width: width, height: height, frames: frames).dropFirst(warmup).sorted()
                guard t.count == frames - warmup else { fatalError("incomplete GPU benchmark") }
                let row = String(format: "%-5@ %-7@ %-9@ %9.2f %7.2f", "\(kind.info.name.prefix(5))" as NSString,
                                 (stereo > 0 ? "stereo" : "persp") as NSString, surfaces.label as NSString,
                                 t[t.count / 2], t[t.count * 9 / 10])
                print(row)
            }
        }
    }
    exit(0)
}

// The options sheet, rendered to a PNG for layout checks.
//   PolychoraPreview --sheet out.png [--tab 0…3] [--tree]
if let out = argument("--sheet") {
    guard let tab = Int(argument("--tab") ?? "0"), (0...3).contains(tab) else { usageError("--tab expects 0…3") }
    ConfigureSheet.showsPolytopeTree = CommandLine.arguments.contains("--tree")
    let sheet = ConfigureSheet(settings: PolychoraSettings()) { _ in }
    sheet.select(tab: tab)
    let v = sheet.window.contentView!
    v.layoutSubtreeIfNeeded()
    // --squash: System Settings briefly lays the sheet out shorter while presenting it.
    if CommandLine.arguments.contains("--squash") {
        let full = v.frame.size
        v.setFrameSize(NSSize(width: full.width, height: full.height - 55))
        v.layoutSubtreeIfNeeded()
        v.setFrameSize(full)
        v.layoutSubtreeIfNeeded()
    }
    if CommandLine.arguments.contains("--frames") {
        print("root \(v.frame) window content \(sheet.window.contentView!.frame)")
        for s in v.subviews { print("  \(type(of: s)) \(s.frame) ambiguous=\(s.hasAmbiguousLayout)") }
    }
    let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
    v.cacheDisplay(in: v.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
    exit(0)
}

func snapshotFrame(_ settings: PolychoraSettings) -> FrameState {
    let show = Slideshow(settings: settings, randomStart: false)
    if let timeline = number("--timeline", in: 0...3600) {
        // Replay the clocks as well as the camera: an absolute seek would advance through the pan.
        for _ in 0..<Int(timeline * 60) { show.advance(by: 1.0 / 60) }
        if timeline > show.timelineTime { show.advance(by: timeline - show.timelineTime) }
    } else {
        show.seek(timeline: 10, rotation: 5)
    }
    var frame = show.frame()
    if let time = number("--time") {
        show.seek(timeline: show.timelineTime, rotation: time)
        frame.rotation = show.frame().rotation
    }
    if let highlight = number("--highlight") {
        guard highlight >= 0 else { usageError("--highlight expects nonnegative seconds") }
        frame.highlight = highlight / Slideshow.highlightSeconds(ringSpeed: settings.ringSpeed)
        frame.discoTime = highlight
    }
    if let stereo = number("--stereo", in: 0...1) { frame.stereo = stereo }
    let approach = number("--approach", in: 0...1), yaw = number("--yaw")
    if let approach { frame.approach = approach }
    if let yaw { frame.yaw = yaw * .pi / 180 }
    if (approach ?? 0) != 0 || (yaw ?? 0) != 0 { frame.focus = 0 }
    if let focus = number("--focus", in: 0...1) { frame.focus = focus }
    if let fade = number("--fade", in: 0...1) { frame.fade = fade }
    return frame
}

if let out = argument("--snapshot") {
    var settings = PolychoraSettings()
    settings.polytope = selectedKind() ?? (argument("--timeline") == nil ? .cell120 : nil)
    let (width, height) = dimensions("1600x1000")
    let frame = snapshotFrame(settings)
    let renderer = try makeRenderer()
    settings.theme = renderer.theme.name
    if argument("--coloring") == "rings" { renderer.coloring = .rings }
    switch argument("--surfaces") {
    case "cells": renderer.surfaces = .cells
    case "none": renderer.surfaces = .none
    case "faces", nil: break
    default: usageError("--surfaces expects none|faces|cells")
    }
    if argument("--frame") == "signature" { renderer.frameColored = true }
    renderer.disco = CommandLine.arguments.contains("--disco")
    var snapshot = renderer.snapshot(frame, width: width, height: height)
    if let layout = argument("--overlay"), let shot = snapshot {
        settings.overlayLayout = layout == "compact" ? .compact : .quadrants
        settings.showFPS = CommandLine.arguments.contains("--fps")
        snapshot = renderer.compositeOverlay(frame, settings: settings, onto: shot)
    }
    guard let image = snapshot,
          let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fatalError("snapshot failed") }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("could not write snapshot to \(out)") }
    exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var view: PolychoraView!
    var shaderDate: Date?

    func applicationDidFinishLaunching(_ note: Notification) {
        let defaults = UserDefaults.standard
        let frame = NSRect(x: 0, y: 0, width: 1280, height: 800)
        view = PolychoraView(frame: frame, settings: .load(from: defaults), isPreview: false, shaderSource: loadShader)
        window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        window.title = "Polychora preview"
        window.contentView = view
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()

        shaderDate = modificationDate()
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.checkShader() }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            self?.handle(e) == true ? nil : e
        }
        printHelp()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }

    private func modificationDate() -> Date? {
        try? FileManager.default.attributesOfItem(atPath: shaderURL.path)[.modificationDate] as? Date
    }

    private func checkShader() {
        let d = modificationDate()
        guard d != shaderDate else { return }
        shaderDate = d
        reload()
    }

    private func reload() {
        do { try view.renderer.reloadShaders(); print("shaders reloaded") }
        catch { print("shader error:\n\(error)") }
    }

    private func update(_ change: (inout PolychoraSettings) -> Void) {
        var s = view.settings
        change(&s)
        view.settings = s
        s.save(to: .standard)
        printSettings()
    }

    private func printSettings() {
        let s = view.settings
        print("polytope=\(s.polytope.map { "\($0)" } ?? "all") projection=\(s.projection.label) theme=\(s.theme) " +
              "surfaces=\(s.surfaces.label) material=\(s.cellMaterial.label) insetCells=\(s.insetCells) " +
              "speed=\(s.speed) layout=\(s.overlayLayout.label) fly=\(s.flyThrough.label)")
    }

    private func handle(_ e: NSEvent) -> Bool {
        switch e.keyCode {
        case 124: view.slideshow.skip(1); return true
        case 123: view.slideshow.skip(-1); return true
        default: break
        }
        guard let ch = e.charactersIgnoringModifiers?.lowercased() else { return false }
        let kinds = PolytopeKind.allCases
        switch ch {
        case "1", "2", "3", "4", "5", "6": update { $0.polytope = kinds[Int(ch)! - 1] }
        case "0": update { $0.polytope = nil }
        case "p": update { $0.projection = .init(rawValue: ($0.projection.rawValue + 1) % 3)! }
        case "t":
            update { s in
                let names = Theme.all.map(\.name)
                s.theme = names[((names.firstIndex(of: s.theme) ?? 0) + 1) % names.count]
            }
        case "i": update { $0.showInfo.toggle() }
        case "v": update { $0.flyThrough = .init(rawValue: ($0.flyThrough.rawValue + 1) % 3)! }
        case "l": update { $0.overlayLayout = .init(rawValue: ($0.overlayLayout.rawValue + 1) % 2)! }
        case "c": update { $0.showClock.toggle() }
        case "g": update { $0.showFPS.toggle() }
        case "s":
            update { s in
                let all = PolychoraSettings.Surfaces.allCases
                s.surfaces = all[((all.firstIndex(of: s.surfaces) ?? 0) + 1) % all.count]
            }
        case "a": update { $0.cellMaterial = $0.cellMaterial == .acrylic ? .resin : .acrylic }
        case "x": update { $0.insetCells.toggle() }
        case "m": update { $0.frameColored.toggle() }
        case "d": update { $0.disco.toggle() }
        case "=", "+": update { $0.speed = min($0.speed * 1.25, 8) }
        case "-": update { $0.speed = max($0.speed / 1.25, 0.1) }
        case " ": view.paused.toggle()
        case "r": reload()
        case "f": window.toggleFullScreen(nil)
        case "h": printHelp()
        default: return false
        }
        return true
    }

    private func printHelp() {
        print("""
        keys: ←/→ prev/next · 1-6 pick polytope · 0 cycle all · p projection mode · t theme
              i info · l info layout · v fly-through · c clock · g frame rate · s surfaces
              a acrylic/resin · x inset cells · m frame colours · d disco · +/- speed
              space pause · r reload shaders · f fullscreen · h help
        shader: \(shaderURL.path) (auto-reloads on save)
        """)
        printSettings()
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
